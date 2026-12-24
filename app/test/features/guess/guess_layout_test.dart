import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/models/round_models.dart';
import 'package:histoguessr/core/theme/card_density.dart';
import 'package:histoguessr/core/widgets/answer_caption.dart';
import 'package:histoguessr/core/widgets/app_header.dart';
import 'package:histoguessr/features/guess/guess_layout.dart';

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
      await tester.tap(buttonLabeled('Tahmin et'));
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
    // A12.2: the guessing phase has its own layout (desktop dock); only the
    // round result still uses these tables until A12.2 (b).
    for (final d in CardDensity.values) {
      for (final result in [true]) {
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
          final sidebar = find
              .descendant(
                of: find.byKey(const ValueKey('guess-columns')),
                matching: find.byWidgetPredicate(
                  (w) => w is SizedBox && w.width == 380,
                ),
              )
              .first;
          // Guessing: the column ends at the "Hint / Submit" row (the hints
          // list below it is flexible); result: the whole column.
          final right = result
              ? tester.getSize(sidebar).height
              : tester.getRect(buttonLabeled('Tahmin et')).bottom -
                    tester.getTopLeft(sidebar).dy;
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
          // and the table is not generous either (stays within 8 px)
          expect(
            right,
            greaterThan(
              GuessLayout.rightColumnHeight(
                    d,
                    result
                        ? GuessLayoutPhase.result
                        : GuessLayoutPhase.guessing,
                  ) -
                  8,
            ),
            reason: 'measured $right for ${d.name}: lower the table',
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
        density: tester.widget<ResultHintsCard>(card).density,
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
      for (final result in [true]) {
        testWidgets('${size.width.toInt()}x${size.height.toInt()} '
            '${result ? 'result' : 'guessing'}', (tester) async {
          await open(tester, size: size, result: result);
          expect(tester.takeException(), isNull);
          expect(maxScroll(tester), 0, reason: 'page must not scroll');

          final label = result ? 'Sonraki tur' : 'Tahmin et';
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
      for (final result in [true]) {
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

    test('guessing keeps 120 px for the hints under the buttons', () {
      for (var h = 650.0; h <= 1200; h += 5) {
        final d = GuessLayout.levelFor(h, GuessLayoutPhase.guessing);
        if (d == CardDensity.tiny) continue;
        final left =
            h -
            GuessLayout.headerHeight(d) -
            GuessLayout.topPaddingFor(d) -
            GuessLayout.bottomPaddingFor(d) -
            GuessLayout.rightColumnHeight(d, GuessLayoutPhase.guessing) -
            d.sectionGap;
        expect(
          left,
          greaterThanOrEqualTo(GuessLayout.hintsReserve),
          reason: '$h',
        );
      }
    });

    test('tall windows keep the design (normal)', () {
      expect(
        GuessLayout.levelFor(1050, GuessLayoutPhase.guessing),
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
  });
}
