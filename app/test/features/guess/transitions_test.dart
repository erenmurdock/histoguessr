import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/guess_models.dart';
import 'package:histoguessr/core/api/models/resume_models.dart';
import 'package:histoguessr/core/api/models/round_models.dart';
import 'package:histoguessr/core/theme/app_motion.dart';
import 'package:histoguessr/core/widgets/app_button.dart';
import 'package:histoguessr/core/widgets/film_frame.dart';
import 'package:histoguessr/core/widgets/flap_number.dart';
import 'package:histoguessr/core/widgets/input_modality.dart';
import 'package:histoguessr/core/widgets/photo_stage.dart';
import 'package:histoguessr/features/guess/guess_controller.dart';
import 'package:histoguessr/features/guess/guess_screen.dart';
import 'package:histoguessr/features/guess/guess_state.dart';
import 'package:histoguessr/features/guess/mobile/mobile_guess_view.dart';

import '../../helpers/fake_game_api.dart';
import '../../helpers/golden_helpers.dart' show loadGoldenFonts;
import 'guess_test_app.dart';

const _next = ValueKey('next-round');

Future<void> _frames(WidgetTester tester, Duration total) async {
  const step = Duration(milliseconds: 16);
  var left = total;
  while (left > Duration.zero) {
    final d = left < step ? left : step;
    await tester.pump(d);
    left -= d;
  }
}

GuessState _state(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(GuessScreen)))
        .read(guessControllerProvider('g1'));

String _flaps(WidgetTester tester, String key) =>
    tester.widget<FlapNumber>(find.byKey(ValueKey(key))).text;

int _startRounds(GuessTestEnv env) =>
    env.api.calls.where((c) => c == 'startRound').length;

bool _nextEnabled(WidgetTester tester) =>
    tester.widget<AppButton>(find.byKey(_next)).onPressed != null;

/// X position of a film frame on the screen (inside its slide transform).
double _frameX(WidgetTester tester, String roundId) => tester
    .getTopLeft(
      find
          .descendant(
            of: find.byKey(ValueKey('frame-$roundId')),
            matching: find.byType(RepaintBoundary),
          )
          .first,
    )
    .dx;

void _reduceMotion(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

/// An image that arrives when the test says so.
class _LateImage extends ImageProvider<_LateImage> {
  final Completer<ImageInfo> completer = Completer<ImageInfo>();

  @override
  Future<_LateImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_LateImage>(this);

  @override
  ImageStreamCompleter loadImage(_LateImage key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(completer.future);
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
  setUpAll(loadGoldenFonts);

  late GuessTestEnv env;
  setUp(() => env = GuessTestEnv());

  /// Round 1 of 5: pin, guess, result. [settle] = let the result sequence
  /// end.
  Future<void> reachResult(
    WidgetTester tester, {
    GuessResult? result,
    bool settle = true,
    Size size = const Size(1440, 900),
  }) async {
    env.api.startRounds.add(
      makeStart(makeRound(), game: makeGame(total: 0, played: 0)),
    );
    await env.pump(tester, size: size);
    await tester.tap(find.byKey(const ValueKey('fake-map')));
    await tester.pump(const Duration(milliseconds: 10));
    env.api.guessResults.add(result ?? makeResult(guessYear: 1850));
    await tester.tap(buttonLabeled('Tahmin et'));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    if (settle) await _frames(tester, const Duration(milliseconds: 2800));
  }

  RoundStart round2() => makeStart(
    makeRound(id: 'round-2', number: 2),
    game: makeGame(total: 7000, played: 1),
  );

  group('next round: film slide', () {
    testWidgets('slide and start_round start together, one request', (
      tester,
    ) async {
      await reachResult(tester);
      final before = _startRounds(env);
      env.api.startRoundGate = Completer<void>();
      env.api.startRounds.add(round2());

      await tester.tap(find.byKey(_next));
      // The request went out in the same frame as the slide started.
      expect(_startRounds(env), before + 1);
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.byKey(const ValueKey('dark-frame')), findsOneWidget);
      expect(find.byKey(const ValueKey('frame-round-1')), findsOneWidget);
      expect(_state(tester).advancing, isTrue);
      expect(_state(tester).phase, GuessPhase.result);
      expect(_nextEnabled(tester), isFalse);

      // A double click is no second request.
      await tester.tap(find.byKey(_next), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 16));
      expect(_startRounds(env), before + 1);

      env.api.startRoundGate!.complete();
      await _frames(tester, const Duration(seconds: 1));
      expect(_startRounds(env), before + 1);
      expect(_state(tester).round!.roundId, 'round-2');
    });

    testWidgets('slow start_round: dark frame, then the round', (tester) async {
      await reachResult(tester);
      env.api.startRoundGate = Completer<void>();
      env.api.startRounds.add(round2());
      await tester.tap(find.byKey(_next));
      await _frames(tester, const Duration(milliseconds: 1200));

      // The slide is over; the empty frame waits in place.
      expect(find.byKey(const ValueKey('dark-frame')), findsOneWidget);
      expect(find.byKey(const ValueKey('frame-round-1')), findsOneWidget);
      expect(_state(tester).phase, GuessPhase.result);

      env.api.startRoundGate!.complete();
      await tester.pump();
      await tester.pump();
      expect(_state(tester).phase, GuessPhase.playing);
      expect(find.byKey(const ValueKey('frame-round-2')), findsOneWidget);
      expect(find.byKey(const ValueKey('dark-frame')), findsNothing);
      // Usable at once: year buttons and the map.
      expect(buttonLabeled('+10'), findsOneWidget);
      await _frames(tester, const Duration(milliseconds: 800));
      expect(find.byKey(const ValueKey('frame-round-1')), findsNothing);
    });

    testWidgets('fast start_round: the new frame comes in and rests', (
      tester,
    ) async {
      await reachResult(tester);
      env.api.startRounds.add(round2());
      await tester.tap(find.byKey(_next));
      await tester.pump();
      await tester.pump();
      // The round is there long before the slide ends.
      expect(_state(tester).round!.roundId, 'round-2');
      expect(find.byKey(const ValueKey('frame-round-1')), findsOneWidget);
      final x0 = _frameX(tester, 'round-2');
      await _frames(tester, const Duration(milliseconds: 400));
      final x1 = _frameX(tester, 'round-2');
      expect(x1, lessThan(x0));

      await _frames(tester, const Duration(milliseconds: 600));
      // End state: one frame, in place; the map cover is gone; the guess
      // cards are in.
      expect(find.byKey(const ValueKey('frame-round-1')), findsNothing);
      expect(
        _frameX(tester, 'round-2'),
        closeTo(
          tester.getTopLeft(find.byKey(const ValueKey('film-frame'))).dx + 18,
          0.5,
        ),
      );
      final covers = find.byWidgetPredicate(
        (w) =>
            w is FadeTransition &&
            w.child is IgnorePointer &&
            w.opacity.value > 0,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('where-card')),
          matching: covers,
        ),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('dark-frame')), findsNothing);
    });

    testWidgets('failing start_round: the frame slides back, error, retry', (
      tester,
    ) async {
      await reachResult(tester);
      final x = _frameX(tester, 'round-1');
      env.api.startRoundGate = Completer<void>();
      env.api.startRounds.add(const NetworkError());
      await tester.tap(find.byKey(_next));
      await _frames(tester, const Duration(milliseconds: 500));
      expect(_frameX(tester, 'round-1'), lessThan(x));

      env.api.startRoundGate!.complete();
      await _frames(tester, const Duration(milliseconds: 600));
      // Back on its place, the old result stays, the error shows.
      expect(_frameX(tester, 'round-1'), closeTo(x, 0.5));
      expect(find.byKey(const ValueKey('dark-frame')), findsNothing);
      expect(_state(tester).phase, GuessPhase.result);
      expect(_state(tester).advancing, isFalse);
      expect(_state(tester).actionError, isA<NetworkError>());
      expect(_nextEnabled(tester), isTrue);

      env.api.startRoundGate = null;
      env.api.startRounds.add(round2());
      await tester.tap(find.byKey(_next));
      await _frames(tester, const Duration(seconds: 1));
      expect(_state(tester).round!.roundId, 'round-2');
      expect(find.byKey(const ValueKey('frame-round-1')), findsNothing);
    });

    testWidgets('year spin: quick steps from the last guess, then 1900', (
      tester,
    ) async {
      await reachResult(tester);
      env.api.startRounds.add(round2());
      await tester.tap(find.byKey(_next));
      await tester.pump();
      await tester.pump();
      final seen = <String>{_flaps(tester, 'dock-year-flaps')};
      // The board turns fast while it runs through the years (D3).
      expect(
        tester
            .widget<FlapNumber>(find.byKey(const ValueKey('dock-year-flaps')))
            .turnDuration,
        AppMotion.flapTurnFast,
      );
      for (var i = 0; i < 8; i++) {
        await tester.pump(AppMotion.yearSpinStep);
        seen.add(_flaps(tester, 'dock-year-flaps'));
      }
      expect(seen, containsAll(['1850', '1860', '1870', '1880', '1890']));
      expect(_flaps(tester, 'dock-year-flaps'), '1900');
    });

    testWidgets('year and pin work during the slide; a touch ends the spin', (
      tester,
    ) async {
      await reachResult(tester);
      env.api.startRounds.add(round2());
      await tester.tap(find.byKey(_next));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      final shown = int.parse(_flaps(tester, 'dock-year-flaps'));
      expect(shown, isNot(1900));

      // The touch acts on the year the board shows and ends the spin.
      await tester.tap(buttonLabeled('+10'));
      await tester.pump();
      expect(_state(tester).year, shown + 10);
      expect(_flaps(tester, 'dock-year-flaps'), '${shown + 10}');
      await _frames(tester, const Duration(milliseconds: 600));
      expect(_flaps(tester, 'dock-year-flaps'), '${shown + 10}');

      await tester.tap(find.byKey(const ValueKey('fake-map')));
      await tester.pump();
      expect(_state(tester).pin, isNotNull);
      expect(isEnabled(tester, 'Tahmin et'), isTrue);
    });

    testWidgets('one map instance through the whole transition', (
      tester,
    ) async {
      await reachResult(tester);
      expect(env.probe.instances, 1);
      env.api.startRoundGate = Completer<void>();
      env.api.startRounds.add(round2());
      await tester.tap(find.byKey(_next));
      await _frames(tester, const Duration(milliseconds: 300));
      env.api.startRoundGate!.complete();
      await _frames(tester, const Duration(seconds: 1));
      expect(env.probe.instances, 1);
    });

    testWidgets('reduced motion: no slide, the round shows at once', (
      tester,
    ) async {
      _reduceMotion(tester);
      await reachResult(tester);
      env.api.startRoundGate = Completer<void>();
      env.api.startRounds.add(round2());
      await tester.tap(find.byKey(_next));
      await tester.pump();
      expect(find.byKey(const ValueKey('dark-frame')), findsNothing);
      env.api.startRoundGate!.complete();
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('frame-round-1')), findsNothing);
      expect(_flaps(tester, 'dock-year-flaps'), '1900');
      expect(_veil(tester), 0);
    });

    testWidgets('leaving the page mid-slide: no error', (tester) async {
      await reachResult(tester);
      env.api.startRoundGate = Completer<void>();
      env.api.startRounds.add(round2());
      await tester.tap(find.byKey(_next));
      await _frames(tester, const Duration(milliseconds: 200));
      await tester.pumpWidget(const SizedBox());
      env.api.startRoundGate!.complete();
      await _frames(tester, const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('last round: "See results" does not slide', (tester) async {
      env.api.startRounds.add(
        makeStart(
          makeRound(id: 'round-5', number: 5),
          game: makeGame(total: 20000, played: 4),
        ),
      );
      await env.pump(tester, size: const Size(1440, 900));
      await tester.tap(find.byKey(const ValueKey('fake-map')));
      await tester.pump(const Duration(milliseconds: 10));
      env.api.guessResults.add(
        makeResult(
          roundId: 'round-5',
          number: 5,
          game: makeGame(total: 27000, played: 5, status: 'completed'),
        ),
      );
      await tester.tap(buttonLabeled('Tahmin et'));
      await _frames(tester, const Duration(milliseconds: 2800));
      await tester.tap(find.byKey(_next));
      await tester.pump();
      expect(find.byKey(const ValueKey('dark-frame')), findsNothing);
    });
  });

  group('photo develops', () {
    testWidgets('a late photo: dark frame, then it develops', (tester) async {
      final image = _LateImage();
      env = GuessTestEnv(image: (_) => image);
      env.api.startRounds.add(makeStart(makeRound()));
      await env.pump(tester, size: const Size(1440, 900));
      await _frames(tester, const Duration(seconds: 1));
      expect(_veil(tester), 1);
      // Year and map work while the photo is still on its way.
      await tester.tap(buttonLabeled('+10'));
      await tester.pump();
      expect(_state(tester).year, 1910);

      await tester.runAsync(() async {
        final picture = await createTestImage(width: 4, height: 3);
        image.completer.complete(ImageInfo(image: picture));
        await Future<void>.delayed(Duration.zero);
      });
      await tester.pump();
      await tester.pump();
      await tester.pump(AppMotion.develop ~/ 2);
      expect(_veil(tester), inExclusiveRange(0, 1));
      await _frames(tester, AppMotion.develop);
      expect(_veil(tester), 0);
    });
    testWidgets('thumb and full together: thumb develops, full replaces it', (
      tester,
    ) async {
      final thumb = _LateImage();
      final full = _LateImage();
      final asked = <String>[];
      env = GuessTestEnv(
        image: (uri) {
          final isThumb = uri.path.contains('/thumb/');
          asked.add(isThumb ? 'thumb' : 'full');
          return isThumb ? thumb : full;
        },
      );
      env.api.startRounds.add(makeStart(makeRound()));
      await env.pump(tester, size: const Size(1440, 900));
      await _frames(tester, const Duration(milliseconds: 300));
      // Both variants of this round, nothing for another round.
      expect(asked.toSet(), {'thumb', 'full'});
      expect(_veil(tester), 1);
      // Not plain black: a faint light band passes while nothing is there.
      expect(find.byKey(const ValueKey('film-wait-sweep')), findsOneWidget);

      ImageProvider shown() =>
          tester.widget<PhotoStage>(find.byType(PhotoStage).first).image;

      await tester.runAsync(() async {
        final picture = await createTestImage(width: 4, height: 3);
        thumb.completer.complete(ImageInfo(image: picture));
        await Future<void>.delayed(Duration.zero);
      });
      await tester.pump();
      await tester.pump();
      await tester.pump(AppMotion.develop ~/ 2);
      expect(shown(), same(thumb));
      expect(_veil(tester), inExclusiveRange(0, 1));
      expect(find.byKey(const ValueKey('film-wait-sweep')), findsNothing);
      await _frames(tester, AppMotion.develop);
      expect(_veil(tester), 0);

      await tester.runAsync(() async {
        final picture = await createTestImage(width: 8, height: 6);
        full.completer.complete(ImageInfo(image: picture));
        await Future<void>.delayed(Duration.zero);
      });
      await tester.pump();
      await tester.pump();
      expect(shown(), same(full));
      expect(_veil(tester), 0);
    });

    testWidgets('the full image first: the thumb is never shown', (
      tester,
    ) async {
      final thumb = _LateImage();
      final full = _LateImage();
      env = GuessTestEnv(
        image: (uri) => uri.path.contains('/thumb/') ? thumb : full,
      );
      env.api.startRounds.add(makeStart(makeRound()));
      await env.pump(tester, size: const Size(1440, 900));
      await tester.runAsync(() async {
        final picture = await createTestImage(width: 8, height: 6);
        full.completer.complete(ImageInfo(image: picture));
        await Future<void>.delayed(Duration.zero);
      });
      await tester.pump();
      await tester.pump();
      await _frames(tester, AppMotion.develop);
      expect(
        tester.widget<PhotoStage>(find.byType(PhotoStage).first).image,
        same(full),
      );
      expect(_veil(tester), 0);
    });

    testWidgets('reduced motion: the light band stands still', (tester) async {
      _reduceMotion(tester);
      final image = _LateImage();
      env = GuessTestEnv(image: (_) => image);
      env.api.startRounds.add(makeStart(makeRound()));
      await env.pump(tester, size: const Size(1440, 900));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const ValueKey('film-wait-sweep')), findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('dark frame of the next round is not plain black', (
      tester,
    ) async {
      await reachResult(tester);
      env.api.startRoundGate = Completer<void>();
      env.api.startRounds.add(round2());
      await tester.tap(find.byKey(_next));
      await _frames(tester, const Duration(milliseconds: 300));
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('dark-frame')),
          matching: find.byKey(const ValueKey('film-wait-sweep')),
        ),
        findsOneWidget,
      );
      env.api.startRoundGate!.complete();
      await _frames(tester, const Duration(seconds: 1));
    });
  });

  group('result sequence', () {
    testWidgets('order: score, line, pin, then the total with "+7.000"', (
      tester,
    ) async {
      await reachResult(tester, settle: false);
      // The total still shows the old value; the round score is blank.
      expect(_flaps(tester, 'score-flaps'), '0');
      expect(
        tester
            .widget<FlapNumber>(find.byKey(const ValueKey('round-score-flaps')))
            .blank,
        isTrue,
      );
      await _frames(tester, const Duration(milliseconds: 400));
      expect(
        tester
            .widget<FlapNumber>(find.byKey(const ValueKey('round-score-flaps')))
            .blank,
        isFalse,
      );
      expect(env.probe.revealProgress, 0);
      expect(_flaps(tester, 'score-flaps'), '0');

      await _frames(tester, const Duration(milliseconds: 1000));
      expect(env.probe.lineProgress, 1);
      expect(env.probe.revealProgress, greaterThan(0));
      expect(_flaps(tester, 'score-flaps'), '0');

      await _frames(tester, const Duration(milliseconds: 250));
      expect(_flaps(tester, 'score-flaps'), '7.000');
      expect(find.byKey(const ValueKey('score-gain-badge')), findsOneWidget);
      expect(find.text('+7.000'), findsOneWidget);

      await _frames(tester, const Duration(milliseconds: 1200));
      expect(find.byKey(const ValueKey('score-gain-badge')), findsNothing);
    });

    testWidgets('no badge for a 0-point round', (tester) async {
      await reachResult(
        tester,
        settle: false,
        result: makeResult(
          yearScore: 0,
          locationScore: 0,
          game: makeGame(total: 0, played: 1),
        ),
      );
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byKey(const ValueKey('score-gain-badge')), findsNothing);
      }
    });

    testWidgets('a tap skips to the end', (tester) async {
      await reachResult(tester, settle: false);
      await _frames(tester, const Duration(milliseconds: 200));
      await tester.tapAt(const Offset(400, 450));
      await tester.pump();
      expect(env.probe.lineProgress, 1);
      expect(env.probe.revealProgress, 1);
      expect(_flaps(tester, 'score-flaps'), '7.000');
      expect(find.byKey(const ValueKey('score-gain-badge')), findsNothing);
      // Nothing else was asked from the server.
      expect(_startRounds(env), 1);
    });

    testWidgets('Space skips (consumed); the next Enter moves on', (
      tester,
    ) async {
      await reachResult(tester, settle: false);
      await _frames(tester, const Duration(milliseconds: 200));
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(env.probe.revealProgress, 1);
      expect(_startRounds(env), 1);

      env.api.startRounds.add(round2());
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(_startRounds(env), 2);
    });

    testWidgets('Enter does not skip under a dialog', (tester) async {
      await reachResult(tester, settle: false);
      await _frames(tester, const Duration(milliseconds: 100));
      unawaited(
        showDialog<void>(
          context: tester.element(find.byType(GuessScreen)),
          builder: (_) => const Dialog(child: Text('dialog')),
        ),
      );
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      // Not skipped: the total has not turned yet.
      expect(_flaps(tester, 'score-flaps'), '0');
    });

    testWidgets('Space does not skip with the enlarged map open', (
      tester,
    ) async {
      await reachResult(tester, settle: false);
      await _frames(tester, const Duration(milliseconds: 100));
      // Opened without a pointer (a tap would skip on its own).
      (tester.widget(find.byKey(const ValueKey('map-enlarge'))) as dynamic)
          .onPressed();
      await tester.pump();
      // No button holds the focus: only the open map stops the skip.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(_flaps(tester, 'score-flaps'), '0');
    });

    testWidgets('another focused control keeps its Space', (tester) async {
      await reachResult(tester, settle: false);
      await _frames(tester, const Duration(milliseconds: 50));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final focus = FocusManager.instance.primaryFocus;
      expect(focus, isNotNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(_flaps(tester, 'score-flaps'), '0');
    });

    testWidgets('reduced motion: final at once, no badge', (tester) async {
      _reduceMotion(tester);
      await reachResult(tester, settle: false);
      expect(_flaps(tester, 'score-flaps'), '7.000');
      expect(env.probe.revealProgress, 1);
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byKey(const ValueKey('score-gain-badge')), findsNothing);
      }
    });

    testWidgets('a restored result plays nothing; the total is right', (
      tester,
    ) async {
      env.api.resumes.add(
        ResumeResult(
          game: makeGame(total: 7000, played: 1),
          round: makeRound(),
          result: makeResult(),
        ),
      );
      InputModality.reset();
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(env.app());
      var sawResult = false;
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        if (find.byKey(const ValueKey('score-flaps')).evaluate().isEmpty) {
          continue;
        }
        if (_state(tester).phase != GuessPhase.result) continue;
        sawResult = true;
        // From the very first frame: the new total, no badge, final map.
        expect(_flaps(tester, 'score-flaps'), '7.000');
        expect(find.byKey(const ValueKey('score-gain-badge')), findsNothing);
        expect(
          tester
              .widget<FlapNumber>(
                find.byKey(const ValueKey('round-score-flaps')),
              )
              .blank,
          isFalse,
        );
      }
      expect(sawResult, isTrue);
      expect(env.probe.controller!.resultReveal, 1);
      expect(env.probe.controller!.resultLineProgress, 1);
    });
  });

  group('small motions', () {
    testWidgets('last 10 s: the time chip turns marker-red', (tester) async {
      env.api.startRounds.add(
        makeStart(makeRound(deadline: t0.add(const Duration(seconds: 12)))),
      );
      await env.pump(tester, size: const Size(1440, 900));
      Color chip() =>
          (tester
                      .widget<Container>(
                        find.byKey(const ValueKey('time-chip-box')),
                      )
                      .decoration!
                  as BoxDecoration)
              .color!;
      final calm = chip();
      env.clock.advance(const Duration(seconds: 3));
      env.ticker.tick();
      await tester.pump();
      expect(chip(), isNot(calm));
    });

    testWidgets('a newly opened hint slides in', (tester) async {
      env.api.startRounds.add(makeStart(makeRound()));
      await env.pump(tester, size: const Size(1440, 900));
      env.api.reveals.add(
        HintReveal(roundId: 'round-1', hintsRevealed: 1, hint: hintCard(1)),
      );
      await tester.tap(find.byKey(const ValueKey('dock-hint')));
      await tester.pump();
      await tester.pump();
      final tile = find.byKey(const ValueKey('hint-1'));
      expect(tile, findsOneWidget);
      final fade = tester.widget<FadeTransition>(
        find.ancestor(of: tile, matching: find.byType(FadeTransition)).first,
      );
      expect(fade.opacity.value, lessThan(1));
      await _frames(tester, AppMotion.hintIn);
      expect(fade.opacity.value, 1);
    });
  });

  group('every transition of a full game', () {
    // The slide controller ends each transition "completed"; the next one
    // must start from 0 again (A12.3 fix: resetting the value used to report
    // "dismissed", which read as "went back" and dropped the slide).

    double xOf(WidgetTester tester, String key) => tester
        .getTopLeft(
          find
              .descendant(
                of: find.byKey(ValueKey(key)),
                matching: find.byType(RepaintBoundary),
              )
              .first,
        )
        .dx;

    double widthOf(WidgetTester tester, String key) => tester
        .getSize(
          find
              .descendant(
                of: find.byKey(ValueKey(key)),
                matching: find.byType(RepaintBoundary),
              )
              .first,
        )
        .width;

    Future<void> guess(
      WidgetTester tester,
      int k, {
      required bool phone,
    }) async {
      if (phone) {
        await tester.tap(find.text('Nerede?'));
        await _frames(tester, const Duration(milliseconds: 100));
      }
      await tester.tap(find.byKey(const ValueKey('fake-map')));
      await tester.pump(const Duration(milliseconds: 10));
      env.api.guessResults.add(
        makeResult(
          roundId: 'round-$k',
          number: k,
          guessYear: 1750,
          game: makeGame(total: 7000 * k, played: k),
        ),
      );
      await tester.tap(find.text('Tahmin et'));
      await _frames(tester, const Duration(milliseconds: 2800));
    }

    /// Round k's result → round k+1, with `start_round` held: the frame
    /// and the holes slide, the year runs through steps, the map cover (or
    /// the phone's entering parts) shows.
    Future<void> transition(
      WidgetTester tester,
      int k, {
      required bool phone,
    }) async {
      final prefix = phone ? 'phone-frame' : 'frame';
      final rest = xOf(tester, '$prefix-round-$k');
      final width = widthOf(tester, '$prefix-round-$k');
      env.api.startRoundGate = Completer<void>();
      env.api.startRounds.add(
        makeStart(
          makeRound(id: 'round-${k + 1}', number: k + 1),
          game: makeGame(total: 7000 * k, played: k),
        ),
      );
      await tester.tap(find.text('Sonraki tur'));
      await _frames(tester, const Duration(milliseconds: 400));
      final offset = rest - xOf(tester, '$prefix-round-$k');
      expect(offset, greaterThan(0), reason: 'transition $k→${k + 1}');
      expect(offset, lessThan(width), reason: 'transition $k→${k + 1}');
      if (!phone) {
        final phase = tester
            .widget<FilmFrame>(find.byKey(const ValueKey('film-frame')))
            .phase;
        expect(phase, lessThan(0), reason: 'holes $k→${k + 1}');
      }

      env.api.startRoundGate!.complete();
      await tester.pump();
      await tester.pump();
      expect(_state(tester).round!.roundId, 'round-${k + 1}');
      if (phone) {
        expect(
          tester.widget<MobileGuessView>(find.byType(MobileGuessView)).entering,
          isTrue,
          reason: 'entering $k→${k + 1}',
        );
      } else {
        expect(
          find.byKey(ValueKey('map-cover-round-${k + 1}')),
          findsOneWidget,
          reason: 'map cover $k→${k + 1}',
        );
      }
      final flaps = phone ? 'phone-year-flaps' : 'dock-year-flaps';
      final seen = <int>{};
      for (var i = 0; i < 8; i++) {
        seen.add(int.parse(_flaps(tester, flaps)));
        await tester.pump(AppMotion.yearSpinStep);
      }
      expect(
        seen.where((y) => y > 1750 && y < 1900),
        isNotEmpty,
        reason: 'year spin $k→${k + 1}',
      );
      expect(_flaps(tester, flaps), '1900');
      await _frames(tester, const Duration(milliseconds: 800));
      expect(find.byKey(ValueKey('$prefix-round-$k')), findsNothing);
    }

    Future<void> fullGame(WidgetTester tester, {required bool phone}) async {
      env.api.startRounds.add(
        makeStart(makeRound(), game: makeGame(total: 0, played: 0)),
      );
      await env.pump(
        tester,
        size: phone ? const Size(390, 844) : const Size(1440, 900),
      );
      for (var k = 1; k <= 4; k++) {
        await guess(tester, k, phone: phone);
        await transition(tester, k, phone: phone);
      }
      await guess(tester, 5, phone: phone);
      expect(find.text('Sonuçları gör'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }

    testWidgets('desktop: all four transitions slide', (tester) async {
      await fullGame(tester, phone: false);
    });

    testWidgets('phone: all four transitions slide', (tester) async {
      await fullGame(tester, phone: true);
    });

    testWidgets('a failed transition, then a successful one slides', (
      tester,
    ) async {
      env.api.startRounds.add(
        makeStart(makeRound(), game: makeGame(total: 0, played: 0)),
      );
      await env.pump(tester, size: const Size(1440, 900));
      await guess(tester, 1, phone: false);
      env.api.startRoundGate = Completer<void>();
      env.api.startRounds.add(const NetworkError());
      await tester.tap(find.text('Sonraki tur'));
      await _frames(tester, const Duration(milliseconds: 500));
      env.api.startRoundGate!.complete();
      await _frames(tester, const Duration(milliseconds: 700));
      expect(_state(tester).actionError, isA<NetworkError>());
      await transition(tester, 1, phone: false);
      await guess(tester, 2, phone: false);
      await transition(tester, 2, phone: false);
    });
  });
}
