import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/models/round_models.dart';
import 'package:histoguessr/core/theme/card_density.dart';
import 'package:histoguessr/core/widgets/answer_caption.dart';
import 'package:histoguessr/core/widgets/app_header.dart';
import 'package:histoguessr/core/widgets/where_card.dart';
import 'package:histoguessr/core/widgets/year_slider_card.dart';
import 'package:histoguessr/features/guess/guess_layout.dart';
import 'package:histoguessr/features/guess/hints_block.dart';

import '../../helpers/fake_game_api.dart';
import '../../helpers/golden_helpers.dart' show loadGoldenFonts;
import 'guess_test_app.dart';

HintCard _longHint(int n) => HintCard(
  position: n,
  titleTr: 'Çok uzun bir ipucu başlığı numara $n',
  titleEn: 'A very long hint title number $n',
  bodyTr:
      'Bu ipucunun açıklaması bilerek çok uzun tutuldu; fotoğrafın çekildiği '
      'dönemi, yeri ve kullanılan tekniği ayrıntılı biçimde anlatan birkaç '
      'cümleden oluşuyor ve birden çok satıra yayılıyor.',
  bodyEn: 'x',
);

final Finder _bigYear = find.byWidgetPredicate(
  (w) => w is Text && w.data == '1900' && (w.style?.fontSize ?? 0) >= 30,
  description: 'the big year readout',
);

/// Layout tiers of the wide guess / round result screens (A5.4 browser fix):
/// no page scroll from a window height of 650 px, the table of measured
/// heights in `GuessLayout` stays true, the 1440×900 look is unchanged.
void main() {
  setUpAll(loadGoldenFonts);

  late GuessTestEnv env;
  setUp(() => env = GuessTestEnv());

  Future<void> open(
    WidgetTester tester, {
    required Size size,
    required bool result,
    CardDensity? density,
    bool withHints = true,
    List<HintCard>? hints,
  }) async {
    env.api.startRounds.add(
      makeStart(
        makeRound(
          hints:
              hints ??
              (result && withHints
                  ? [_longHint(1), _longHint(2), _longHint(3)]
                  : const []),
          deadline: result ? null : t0.add(const Duration(seconds: 84)),
        ),
        game: makeGame(total: 6000, played: 1),
      ),
    );
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(env.app(density: density));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    if (result) {
      await tester.tap(find.byKey(const ValueKey('fake-map')));
      await tester.pump(const Duration(milliseconds: 10));
      env.api.guessResults.add(
        makeResult(
          hintPenalty: 1000,
          guessYear: 1890,
          yearMin: 1905,
          yearMax: 1905,
        ),
      );
      await tester.tap(buttonLabeled('Tahmini gönder'));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      await tester.pump(const Duration(seconds: 2));
    }
  }

  /// Scroll extent of the PAGE (the outermost scrollable; the hints block
  /// may have its own inside).
  double maxScroll(WidgetTester tester) => tester
      .state<ScrollableState>(
        find
            .descendant(
              of: find.byType(Scaffold),
              matching: find.byType(Scrollable),
            )
            .first,
      )
      .position
      .maxScrollExtent;

  group('measured heights match the table (drift guard)', () {
    for (final d in CardDensity.values) {
      for (final result in [false, true]) {
        testWidgets('${d.name} ${result ? 'result' : 'guessing'}', (
          tester,
        ) async {
          await open(
            tester,
            size: const Size(1440, 3000),
            result: result,
            density: d,
          );
          final header = tester.getSize(find.byType(AppHeader)).height;
          expect(
            header,
            lessThanOrEqualTo(GuessLayout.headerHeight(d) + 1),
            reason: 'top bar',
          );
          final right = tester
              .getSize(
                find
                    .descendant(
                      of: find.byKey(const ValueKey('guess-columns')),
                      matching: find.byWidgetPredicate(
                        (w) => w is SizedBox && w.width == 380,
                      ),
                    )
                    .first,
              )
              .height;
          expect(
            right,
            lessThanOrEqualTo(
              GuessLayout.rightColumnHeight(
                d,
                result ? GuessLayoutPhase.result : GuessLayoutPhase.guessing,
              ),
            ),
            reason: 'right column of ${d.name} grew: update the table',
          );
        });
      }
    }

    testWidgets('result hints card: measured height matches the widget', (
      tester,
    ) async {
      await open(tester, size: const Size(1440, 900), result: true);
      final card = find.byType(ResultHintsCard);
      final size = tester.getSize(card);
      final h = ResultHintsCard.measureHeight(
        tester.element(card),
        title: 'Bu karedeki ipuçları',
        hints: [
          for (final x in [_longHint(1), _longHint(2), _longHint(3)])
            ResultHint(title: x.titleTr, body: x.bodyTr),
        ],
        width: size.width,
        density: CardDensity.compact,
      );
      expect(h, closeTo(size.height, 2));
    });
  });

  group('no page scroll from a 650 px window; actions stay visible', () {
    const sizes = [
      Size(1920, 910),
      Size(1536, 730),
      Size(1440, 800),
      Size(1366, 650),
    ];
    for (final size in sizes) {
      for (final result in [false, true]) {
        testWidgets('${size.width.toInt()}x${size.height.toInt()} '
            '${result ? 'result' : 'guessing'}', (tester) async {
          await open(tester, size: size, result: result);
          expect(tester.takeException(), isNull);
          expect(maxScroll(tester), 0, reason: 'page must not scroll');

          final label = result ? 'Sonraki tur' : 'Tahmini gönder';
          final button = tester.getRect(buttonLabeled(label));
          expect(button.bottom, lessThanOrEqualTo(size.height));
          expect(button.top, greaterThanOrEqualTo(0));

          // the photo keeps 3:2
          final photo = tester.getSize(
            find.byKey(const ValueKey('photo-round-1')),
          );
          expect(photo.width / photo.height, closeTo(1.5, 0.02));
        });
      }
    }

    testWidgets('1366x650 result without hints', (tester) async {
      await open(
        tester,
        size: const Size(1366, 650),
        result: true,
        withHints: false,
      );
      expect(tester.takeException(), isNull);
      expect(maxScroll(tester), 0);
    });

    testWidgets('1366x600: scrolling is allowed, but no overflow error', (
      tester,
    ) async {
      for (final result in [false, true]) {
        await open(tester, size: const Size(1366, 600), result: result);
        expect(tester.takeException(), isNull);
      }
    });
  });

  group('levels', () {
    test('the level gets denser as the window gets lower', () {
      for (final phase in GuessLayoutPhase.values) {
        var last = -1;
        for (var h = 1200.0; h >= 500; h -= 10) {
          final level = GuessLayout.levelFor(h, phase).index;
          expect(level, greaterThanOrEqualTo(last), reason: '$h $phase');
          last = level;
        }
      }
    });

    test('1440x900 guessing is the existing "compact" look', () {
      expect(
        GuessLayout.levelFor(900, GuessLayoutPhase.guessing),
        CardDensity.compact,
      );
    });

    test('tall windows keep the design (normal)', () {
      expect(
        GuessLayout.levelFor(1000, GuessLayoutPhase.guessing),
        CardDensity.normal,
      );
      expect(
        GuessLayout.levelFor(1080, GuessLayoutPhase.result),
        CardDensity.normal,
      );
    });

    test('650 px and up always fit a level', () {
      for (final phase in GuessLayoutPhase.values) {
        for (var h = 650.0; h <= 1200; h += 5) {
          final d = GuessLayout.levelFor(h, phase);
          final needed =
              GuessLayout.headerHeight(d) +
              GuessLayout.topPaddingFor(d) +
              GuessLayout.rightColumnHeight(d, phase) +
              GuessLayout.bottomPaddingFor(d);
          expect(h, greaterThanOrEqualTo(needed), reason: '$h $phase');
        }
      }
    });
  });

  group('what each level shows', () {
    Future<void> guessing(WidgetTester tester, CardDensity d) =>
        open(tester, size: const Size(1440, 1400), result: false, density: d);

    testWidgets('normal: descriptions, tip, big year', (tester) async {
      await guessing(tester, CardDensity.normal);
      expect(
        find.textContaining('Haritaya tıkla', findRichText: true),
        findsOneWidget,
      );
      expect(find.textContaining('Kıyafetlere'), findsOneWidget);
    });

    testWidgets('compact: descriptions gone, the photo tip stays', (
      tester,
    ) async {
      await guessing(tester, CardDensity.compact);
      expect(find.textContaining('Haritaya tıkla'), findsNothing);
      expect(find.textContaining('Kıyafetlere'), findsOneWidget);
    });

    testWidgets('tight: the photo tip is gone too, but stays in Semantics', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await guessing(tester, CardDensity.tight);
      expect(find.textContaining('Kıyafetlere'), findsNothing);
      expect(
        find.bySemanticsLabel(RegExp('Kıyafetlere, mimariye')),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('tight: hidden hints stay available to screen readers', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await guessing(tester, CardDensity.tight);
      expect(find.bySemanticsLabel(RegExp('Haritaya tıkla')), findsWidgets);
      handle.dispose();
    });

    testWidgets('tiny: small year digits, 40 px step buttons, 160 px map', (
      tester,
    ) async {
      await guessing(tester, CardDensity.tiny);
      final year = tester.widget<Text>(_bigYear);
      expect(year.style!.fontSize, 32);
      final minus10 = tester.getSize(find.text('−10'));
      expect(minus10.height, lessThan(40));
      final step = find.ancestor(
        of: find.text('−10'),
        matching: find.byType(Container),
      );
      expect(tester.getSize(step.first).height, 40);
      expect(
        tester.getSize(find.byKey(const ValueKey('fake-map'))).height,
        closeTo(160, 2), // inside the 1 px border
      );
    });

    testWidgets('normal: the year and the map are the design sizes', (
      tester,
    ) async {
      await guessing(tester, CardDensity.normal);
      expect(tester.widget<Text>(_bigYear).style!.fontSize, 56);
      expect(
        tester.getSize(find.byKey(const ValueKey('fake-map'))).height,
        greaterThanOrEqualTo(198), // 200 minus the border
      );
      expect(find.byType(YearSliderCard), findsOneWidget);
      expect(find.byType(WhereCard), findsOneWidget);
    });

    testWidgets('result: compact hides the explanations, tiny is one line', (
      tester,
    ) async {
      await open(
        tester,
        size: const Size(1440, 1400),
        result: true,
        density: CardDensity.compact,
      );
      expect(find.byKey(const ValueKey('distance-summary')), findsNothing);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('year-summary'))).data,
        '15 yıl fark.',
      );
    });

    testWidgets('result tiny: "Bu tur" and the score share one line', (
      tester,
    ) async {
      await open(
        tester,
        size: const Size(1440, 1400),
        result: true,
        density: CardDensity.tiny,
      );
      final title = tester.getCenter(find.text('Bu tur'));
      final score = tester.getCenter(find.byKey(const ValueKey('round-score')));
      final outOf = tester.getCenter(find.text('/ 10.000 puan'));
      expect((title.dy - score.dy).abs(), lessThan(14));
      expect((outOf.dy - score.dy).abs(), lessThan(14));
      expect(title.dx, lessThan(score.dx));
      expect(score.dx, lessThan(outOf.dx));
    });
  });

  group('result: zoom buttons at the photo top right', () {
    Finder photoButtons(WidgetTester tester) => find.descendant(
      of: find.byKey(const ValueKey('photo-round-1')),
      matching: find.byWidgetPredicate(
        (w) => w.runtimeType.toString() == 'AppIconButton',
      ),
    );

    testWidgets('closed and with the enlarged map panel open', (tester) async {
      await open(tester, size: const Size(1440, 1000), result: true);
      final photo = tester.getRect(find.byKey(const ValueKey('photo-round-1')));
      for (final b in photoButtons(tester).evaluate()) {
        final r = tester.getRect(find.byElementPredicate((e) => e == b));
        expect(r.top, lessThan(photo.top + 40));
        expect(r.right, greaterThan(photo.center.dx));
      }

      // open the result map panel
      await tester.tap(
        find.byWidgetPredicate(
          (w) =>
              w.runtimeType.toString() == 'AppIconButton' &&
              (w as dynamic).semanticLabel == 'Haritayı büyüt',
        ),
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byKey(const ValueKey('map-panel')), findsOneWidget);
      for (final b in photoButtons(tester).evaluate()) {
        final r = tester.getRect(find.byElementPredicate((e) => e == b));
        expect(r.top, lessThan(photo.top + 40), reason: 'still top');
        expect(r.right, greaterThan(photo.center.dx));
      }
    });

    testWidgets('they do not touch the answer caption', (tester) async {
      await open(tester, size: const Size(1440, 1000), result: true);
      final caption = tester.getRect(
        find.byKey(const ValueKey('answer-headline')),
      );
      for (final b in photoButtons(tester).evaluate()) {
        final r = tester.getRect(find.byElementPredicate((e) => e == b));
        expect(r.overlaps(caption), isFalse);
      }
    });

    testWidgets('guessing phase: A5.3c placement is unchanged (bottom)', (
      tester,
    ) async {
      await open(tester, size: const Size(1440, 1000), result: false);
      final photo = tester.getRect(find.byKey(const ValueKey('photo-round-1')));
      for (final b in photoButtons(tester).evaluate()) {
        final r = tester.getRect(find.byElementPredicate((e) => e == b));
        expect(r.bottom, greaterThan(photo.center.dy));
      }
    });
  });

  group('hints opened while guessing (A5.4 follow-up)', () {
    final threeLong = [_longHint(1), _longHint(2), _longHint(3)];
    final veryLong = HintCard(
      position: 1,
      titleTr: 'Aşırı uzun ipucu',
      titleEn: 'Extremely long hint',
      bodyTr: List.filled(40, _longHint(1).bodyTr).join(' '),
      bodyEn: 'x',
    );

    for (final size in const [Size(1440, 800), Size(1366, 650)]) {
      testWidgets('${size.width.toInt()}x${size.height.toInt()}: 3 long hints, '
          'no page scroll, full text', (tester) async {
        await open(tester, size: size, result: false, hints: threeLong);
        expect(tester.takeException(), isNull);
        expect(maxScroll(tester), 0, reason: 'the page must not scroll');

        // every hint text is shown in full (no ellipsis, no cut)
        for (final h in threeLong) {
          final bodies = find.text(h.bodyTr);
          expect(bodies, findsWidgets);
          for (final text in tester.widgetList<Text>(bodies)) {
            expect(text.maxLines, isNull);
            expect(text.overflow, isNot(TextOverflow.ellipsis));
          }
        }
        // and nothing needs the inner scroll
        final inner = find.byKey(const ValueKey('hints-scroll'));
        if (inner.evaluate().isNotEmpty) {
          final pos = tester
              .state<ScrollableState>(
                find.descendant(of: inner, matching: find.byType(Scrollable)),
              )
              .position;
          if (size.height >= 800) {
            expect(pos.maxScrollExtent, 0, reason: 'hints fit without scroll');
          }
        }

        // the hints are inside the left column and the window
        final photo = tester.getRect(
          find.byKey(const ValueKey('photo-round-1')),
        );
        final hint3 = tester.getRect(find.byKey(const ValueKey('hint-3')));
        expect(hint3.top, greaterThanOrEqualTo(photo.bottom));
        if (size.height >= 800) {
          expect(hint3.bottom, lessThanOrEqualTo(size.height));
        }
        // Submit stays visible
        expect(
          tester.getRect(buttonLabeled('Tahmini gönder')).bottom,
          lessThanOrEqualTo(size.height),
        );
      });
    }

    testWidgets('1920x910: hints as wide as the photo, photo + sidebar '
        'adjacent (24 px) and centred, no page scroll', (tester) async {
      await open(
        tester,
        size: const Size(1920, 910),
        result: false,
        hints: threeLong,
      );
      expect(tester.takeException(), isNull);
      expect(maxScroll(tester), 0);

      final photo = tester.getRect(find.byKey(const ValueKey('photo-round-1')));
      final grid = tester.getRect(find.byType(GuessHintsBlock));
      expect(grid.width, closeTo(photo.width, 0.5));
      expect(grid.left, closeTo(photo.left, 0.5));

      final sidebar = tester.getRect(
        find
            .descendant(
              of: find.byKey(const ValueKey('guess-columns')),
              matching: find.byWidgetPredicate(
                (w) => w is SizedBox && w.width == 380,
              ),
            )
            .first,
      );
      expect(sidebar.left - photo.right, closeTo(24, 0.5));
      // the block is centred (A5.3c rule)
      expect(photo.left, closeTo(1920 - sidebar.right, 1));
      // texts whole
      for (final h in threeLong) {
        for (final t in tester.widgetList<Text>(find.text(h.bodyTr))) {
          expect(t.maxLines, isNull);
        }
      }
    });

    testWidgets('narrow photo: the grid drops to 2 or 1 columns, no cut', (
      tester,
    ) async {
      await open(
        tester,
        size: const Size(1366, 650),
        result: false,
        hints: threeLong,
      );
      final photo = tester.getRect(find.byKey(const ValueKey('photo-round-1')));
      final grid = tester.getRect(find.byType(GuessHintsBlock));
      expect(grid.width, closeTo(photo.width, 0.5));
      final a = tester.getTopLeft(find.byKey(const ValueKey('hint-1')));
      final c = tester.getTopLeft(find.byKey(const ValueKey('hint-3')));
      // either side by side (3 columns) or wrapped (2 / 1 columns)
      expect(c.dy >= a.dy, isTrue);
      expect(maxScroll(tester), 0);
    });

    testWidgets('the photo gives way: smaller than the width allows', (
      tester,
    ) async {
      await open(
        tester,
        size: const Size(1440, 901),
        result: false,
        hints: [hintCard(1)],
      );
      final photo = tester.getSize(find.byKey(const ValueKey('photo-round-1')));
      // without hints the photo would be 3:2 at the full column width
      // (~910 x 607 at 1440; the 1440x900 design golden showed 648 high)
      expect(photo.height, lessThan(620));
      expect(photo.width / photo.height, closeTo(1.5, 0.02));
      // the hint card is wholly inside the window
      final hint = tester.getRect(find.byKey(const ValueKey('hint-1')));
      expect(hint.bottom, lessThanOrEqualTo(901));
    });

    for (final size in const [Size(1440, 800), Size(1366, 650)]) {
      testWidgets(
        '${size.width.toInt()}x${size.height.toInt()}: a huge hint text '
        'scrolls inside the hints area only',
        (tester) async {
          await open(tester, size: size, result: false, hints: [veryLong]);
          expect(tester.takeException(), isNull);
          expect(maxScroll(tester), 0, reason: 'never the page');
          final inner = find.byKey(const ValueKey('hints-scroll'));
          expect(inner, findsOneWidget);
          final pos = tester
              .state<ScrollableState>(
                find.descendant(of: inner, matching: find.byType(Scrollable)),
              )
              .position;
          expect(pos.maxScrollExtent, greaterThan(0));
          expect(
            tester.getRect(buttonLabeled('Tahmini gönder')).bottom,
            lessThanOrEqualTo(size.height),
          );
        },
      );
    }

    testWidgets('a short hint at a tall window: its text is whole, no inner '
        'scroll needed', (tester) async {
      await open(
        tester,
        size: const Size(1440, 1100),
        result: false,
        hints: [hintCard(1)],
      );
      expect(find.text('Gövde 1'), findsOneWidget);
      final inner = find.byKey(const ValueKey('hints-scroll'));
      final pos = tester
          .state<ScrollableState>(
            find.descendant(of: inner, matching: find.byType(Scrollable)),
          )
          .position;
      expect(pos.maxScrollExtent, 0);
    });
  });
}
