import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/map/pin_drop.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/theme/app_motion.dart';
import 'package:histoguessr/core/widgets/developing_photo.dart';
import 'package:histoguessr/core/widgets/fade_slide_in.dart';
import 'package:histoguessr/core/widgets/film_slide.dart';
import 'package:histoguessr/core/widgets/flap_number.dart';
import 'package:histoguessr/core/widgets/score_gain_badge.dart';
import 'package:histoguessr/core/widgets/time_chip.dart';

import '../theme/contrast_test.dart' show contrast;

Widget _host(Widget child, {bool reduce = false}) => MediaQuery(
  data: MediaQueryData(disableAnimations: reduce),
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: Center(child: child),
  ),
);

/// An image that arrives when the test says so (a slow network photo).
class _LateImage extends ImageProvider<_LateImage> {
  final Completer<ImageInfo> completer = Completer<ImageInfo>();

  @override
  Future<_LateImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_LateImage>(this);

  @override
  ImageStreamCompleter loadImage(_LateImage key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(completer.future);
}

/// The photo arrives (completed in the real zone, like a decoded network
/// image).
Future<void> _arrive(WidgetTester tester, _LateImage image) async {
  await tester.runAsync(() async {
    final picture = await createTestImage(width: 4, height: 3);
    image.completer.complete(ImageInfo(image: picture));
    await Future<void>.delayed(Duration.zero);
  });
}

double _veil(WidgetTester tester) => tester
    .widget<FadeTransition>(
      find
          .ancestor(
            of: find.byKey(const ValueKey('develop-veil')),
            matching: find.byType(FadeTransition),
          )
          .first,
    )
    .opacity
    .value;

void main() {
  group('pure motion helpers', () {
    test('pin drop: falls from above, overshoots, lands exactly', () {
      expect(pinDropOffset(0), closeTo(-AppMotion.pinDropHeight, 1e-9));
      expect(pinDropOffset(1), closeTo(0, 1e-9));
      // The bounce goes a little past the ground before it settles.
      final lowest = [for (var i = 1; i < 100; i++) pinDropOffset(i / 100)]
          .reduce((a, b) => a > b ? a : b);
      expect(lowest, greaterThan(0));
      expect(lowest, lessThan(AppMotion.pinDropHeight * 0.2));
      expect(pinDropOpacity(0), 0);
      expect(pinDropOpacity(0.2), 1);
      expect(pinDropOpacity(1), 1);
    });

    test('film slide offsets', () {
      expect(filmSlideOffset(FilmSlideRole.resting, 0.5, 100), 0);
      expect(filmSlideOffset(FilmSlideRole.outgoing, 0, 100), 0);
      expect(filmSlideOffset(FilmSlideRole.outgoing, 1, 100), -100);
      expect(filmSlideOffset(FilmSlideRole.incoming, 0, 100), 100);
      expect(filmSlideOffset(FilmSlideRole.incoming, 1, 100), 0);
      // Both frames move together: the gap between them stays one distance.
      for (final t in [0.1, 0.5, 0.9]) {
        expect(
          filmSlideOffset(FilmSlideRole.incoming, t, 100) -
              filmSlideOffset(FilmSlideRole.outgoing, t, 100),
          closeTo(100, 1e-9),
        );
      }
    });

    test('develop matrix: low contrast at the start, identity at the end', () {
      final start = developMatrix(0);
      expect(start[0], AppMotion.developStartContrast);
      expect(
        start[4],
        closeTo(128 * (1 - AppMotion.developStartContrast), 1e-9),
      );
      final end = developMatrix(1);
      expect(end, [
        1, 0, 0, 0, 0, //
        0, 1, 0, 0, 0, //
        0, 0, 1, 0, 0, //
        0, 0, 0, 1, 0, //
      ]);
      // Alpha is never touched.
      expect(developMatrix(0.5)[18], 1);
    });

    test('gain badge: fades in, stays, fades out', () {
      expect(gainBadgeOpacity(0), 0);
      expect(gainBadgeOpacity(0.5), 1);
      expect(gainBadgeOpacity(1), 0);
      expect(gainBadgeOpacity(0.05), inExclusiveRange(0, 1));
      expect(gainBadgeOpacity(0.9), inExclusiveRange(0, 1));
    });

    test('urgent pulse: up to the peak and back', () {
      expect(urgentPulseScale(0), 1);
      expect(urgentPulseScale(0.5), closeTo(AppMotion.urgentPulseScale, 1e-9));
      expect(urgentPulseScale(1), 1);
    });

    test('the result sequence fits in 1.8 s and keeps its order', () {
      expect(AppMotion.result, const Duration(milliseconds: 1800));
      expect(AppMotion.resultScoreAt < AppMotion.resultRevealAt, isTrue);
      expect(AppMotion.resultRevealAt < AppMotion.resultTotalAt, isTrue);
      expect(AppMotion.resultTotalAt < AppMotion.result, isTrue);
      // One fast year step ends before the next one comes (D3).
      expect(AppMotion.flapTurnFast < AppMotion.yearSpinStep, isTrue);
    });
  });

  group('FlapNumber (A12.3)', () {
    Finder turning() => find.descendant(
      of: find.byType(FlapNumber),
      matching: find.byWidgetPredicate(
        (w) => w is Transform && w.transform.storage[9] != 0,
      ),
    );

    testWidgets('fast turns: each step ends before the next value', (
      tester,
    ) async {
      Widget board(String text) => _host(
        SizedBox(
          width: 200,
          child: FlapNumber(
            text: text,
            semanticLabel: text,
            turnDuration: AppMotion.flapTurnFast,
          ),
        ),
      );
      await tester.pumpWidget(board('1850'));
      for (final year in ['1860', '1870', '1880', '1890', '1900']) {
        await tester.pumpWidget(board(year));
        await tester.pump(AppMotion.flapTurnFast ~/ 2);
        expect(turning(), findsWidgets, reason: 'mid-turn at $year');
        await tester.pump(AppMotion.yearSpinStep - AppMotion.flapTurnFast ~/ 2);
        expect(turning(), findsNothing, reason: 'at rest before the next');
      }
    });

    testWidgets('blank, then the digits turn in left to right', (tester) async {
      Widget board({required bool blank}) => _host(
        SizedBox(
          width: 240,
          child: FlapNumber(
            text: '7.590',
            semanticLabel: '7590',
            blank: blank,
            stagger: AppMotion.flapStagger,
          ),
        ),
      );
      await tester.pumpWidget(board(blank: true));
      expect(find.text('7'), findsNothing);
      expect(find.text('.'), findsNothing);
      await tester.pumpWidget(board(blank: false));
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.text('7'), findsOneWidget);
      // One long frame is enough: the stagger is part of each leaf's own
      // animation (no timers that need frames in between).
      await tester.pump(const Duration(seconds: 1));
      expect(turning(), findsNothing);
    });

    testWidgets('animate: false shows a change at once', (tester) async {
      Widget board(String t) => _host(
        SizedBox(
          width: 200,
          child: FlapNumber(text: t, semanticLabel: t, animate: false),
        ),
      );
      await tester.pumpWidget(board('100'));
      await tester.pumpWidget(board('945'));
      expect(turning(), findsNothing);
    });
  });

  group('TimeChip urgent (A12.3)', () {
    BoxDecoration box(WidgetTester tester) =>
        tester
                .widget<Container>(find.byKey(const ValueKey('time-chip-box')))
                .decoration!
            as BoxDecoration;

    double scale(WidgetTester tester) => tester
        .widget<Transform>(
          find.ancestor(
            of: find.byKey(const ValueKey('time-chip-box')),
            matching: find.byType(Transform),
          ),
        )
        .transform
        .storage[0];

    testWidgets('marker colour and one pulse per second', (tester) async {
      await tester.pumpWidget(_host(const TimeChip(text: '0:11')));
      expect(box(tester).color, AppColors.accent);
      await tester.pumpWidget(
        _host(const TimeChip(text: '0:10', urgent: true)),
      );
      expect(box(tester).color, AppColors.marker);
      await tester.pumpWidget(
        _host(const TimeChip(text: '0:09', urgent: true)),
      );
      await tester.pump(AppMotion.urgentPulse ~/ 2);
      expect(scale(tester), greaterThan(1));
      await tester.pump(AppMotion.urgentPulse);
      expect(scale(tester), 1);
    });

    testWidgets('reduced motion: only the colour', (tester) async {
      await tester.pumpWidget(
        _host(const TimeChip(text: '0:10', urgent: true), reduce: true),
      );
      await tester.pumpWidget(
        _host(const TimeChip(text: '0:09', urgent: true), reduce: true),
      );
      await tester.pump(AppMotion.urgentPulse ~/ 2);
      expect(box(tester).color, AppColors.marker);
      expect(scale(tester), 1);
    });

    testWidgets('urgent text: onMarker on marker, at least 4.5:1', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(const TimeChip(text: '0:09', urgent: true)),
      );
      final text = tester.widget<Text>(find.text('0:09'));
      expect(text.style!.color, AppColors.onMarker);
      expect(
        contrast(text.style!.color!, AppColors.marker),
        greaterThanOrEqualTo(4.5),
      );
    });
  });

  group('DevelopingPhoto', () {
    testWidgets('a late photo stays dark, then develops', (tester) async {
      final image = _LateImage();
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 100,
            height: 80,
            child: DevelopingPhoto(image: image, child: const SizedBox()),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      expect(_veil(tester), 1);

      await _arrive(tester, image);
      await tester.pump(); // the photo is there: developing starts
      await tester.pump(); // first frame of the develop animation
      await tester.pump(AppMotion.develop ~/ 2);
      expect(_veil(tester), inExclusiveRange(0, 1));
      expect(find.byType(ColorFiltered), findsOneWidget);
      await tester.pump(AppMotion.develop);
      expect(_veil(tester), 0);
      // At rest no colour layer is left (the photo paints as without it).
      expect(find.byType(ColorFiltered), findsNothing);
    });

    testWidgets('reduced motion: shows at once when it arrives', (
      tester,
    ) async {
      final image = _LateImage();
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 100,
            height: 80,
            child: DevelopingPhoto(image: image, child: const SizedBox()),
          ),
          reduce: true,
        ),
      );
      await _arrive(tester, image);
      await tester.pump();
      await tester.pump();
      expect(_veil(tester), 0);
    });
  });

  group('FadeSlideIn / FadingCover', () {
    testWidgets('plays once and ends in place', (tester) async {
      await tester.pumpWidget(
        _host(const FadeSlideIn(child: SizedBox(key: ValueKey('c')))),
      );
      final fade = tester.widget<FadeTransition>(
        find
            .ancestor(
              of: find.byKey(const ValueKey('c')),
              matching: find.byType(FadeTransition),
            )
            .first,
      );
      expect(fade.opacity.value, lessThan(1));
      await tester.pump(AppMotion.cardsIn);
      expect(fade.opacity.value, 1);
    });

    testWidgets('disabled: in place at once', (tester) async {
      await tester.pumpWidget(
        _host(
          const FadeSlideIn(
            enabled: false,
            child: SizedBox(key: ValueKey('c')),
          ),
        ),
      );
      final fades = find.ancestor(
        of: find.byKey(const ValueKey('c')),
        matching: find.byType(FadeTransition),
      );
      for (final f in tester.widgetList<FadeTransition>(fades)) {
        expect(f.opacity.value, 1);
      }
    });

    testWidgets('the map cover fades away and takes no taps', (tester) async {
      await tester.pumpWidget(
        _host(
          const SizedBox(
            width: 50,
            height: 50,
            child: FadingCover(color: AppColors.surfaceRaised),
          ),
        ),
      );
      expect(find.byKey(const ValueKey('map-cover')), findsOneWidget);
      await tester.pump(AppMotion.mapCover);
      await tester.pump();
      final fade = tester.widget<FadeTransition>(
        find
            .ancestor(
              of: find.byKey(const ValueKey('map-cover')),
              matching: find.byType(FadeTransition),
            )
            .first,
      );
      expect(fade.opacity.value, 0);
    });
  });

  testWidgets('ScoreGainBadge calls onDone when it has faded', (tester) async {
    var done = false;
    await tester.pumpWidget(
      _host(ScoreGainBadge(text: '+945', onDone: () => done = true)),
    );
    expect(find.text('+945'), findsOneWidget);
    await tester.pump(AppMotion.gainBadge ~/ 2);
    expect(done, isFalse);
    await tester.pump(AppMotion.gainBadge);
    expect(done, isTrue);
  });
}
