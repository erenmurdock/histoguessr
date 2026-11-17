import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/models/round_models.dart';
import 'package:histoguessr/core/theme/card_density.dart';
import 'package:histoguessr/core/widgets/answer_caption.dart';
import 'package:histoguessr/core/widgets/app_header.dart';
import 'package:histoguessr/core/widgets/where_card.dart';
import 'package:histoguessr/core/widgets/year_slider_card.dart';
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

HintCard _mediumHint(int n) => HintCard(
  position: n,
  titleTr: 'Orta ipucu $n',
  titleEn: 'Medium hint $n',
  bodyTr: 'Bu ipucunun metni iki satırlık orta uzunlukta tutuldu, daha fazla değil.',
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
              : tester.getRect(buttonLabeled('Tahmini gönder')).bottom -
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
        GuessLayout.levelFor(1030, GuessLayoutPhase.guessing),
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

  group('hints opened while guessing (A5.5: in the right column)', () {
    final threeLong = [_longHint(1), _longHint(2), _longHint(3)];

    Finder sidebarFinder() => find
        .descendant(
          of: find.byKey(const ValueKey('guess-columns')),
          matching: find.byWidgetPredicate(
            (w) => w is SizedBox && w.width == 380,
          ),
        )
        .first;

    ScrollPosition innerPosition(WidgetTester tester) => tester
        .state<ScrollableState>(
          find.descendant(
            of: find.byKey(const ValueKey('hints-scroll')),
            matching: find.byType(Scrollable),
          ),
        )
        .position;

    for (final size in const [
      Size(1920, 910),
      Size(1440, 800),
      Size(1366, 650),
    ]) {
      testWidgets(
        '${size.width.toInt()}x${size.height.toInt()}: 0 / 1 / 3 long hints: '
        'no page scroll, same photo, same button row, full text',
        (tester) async {
          final photos = <Rect>[];
          final buttons = <Rect>[];
          final cases = <List<HintCard>>[
            const [],
            [_longHint(1)],
            threeLong,
          ];
          for (final hints in cases) {
            // a fresh ProviderScope each time (the old one would be reused)
            await tester.pumpWidget(const SizedBox());
            await open(tester, size: size, result: false, hints: hints);
            expect(tester.takeException(), isNull);
            expect(
              maxScroll(tester),
              0,
              reason: '${hints.length} hints: the page must not scroll',
            );
            photos.add(
              tester.getRect(find.byKey(const ValueKey('photo-round-1'))),
            );
            final submit = tester.getRect(buttonLabeled('Tahmini gönder'));
            buttons.add(submit);
            expect(submit.bottom, lessThanOrEqualTo(size.height));

            // every hint text is whole (no ellipsis, no line limit)
            for (final h in hints) {
              for (final t in tester.widgetList<Text>(find.text(h.bodyTr))) {
                expect(t.maxLines, isNull);
                expect(t.overflow, isNot(TextOverflow.ellipsis));
              }
              for (final t in tester.widgetList<Text>(find.text(h.titleTr))) {
                expect(t.maxLines, isNull);
              }
            }
            if (hints.isNotEmpty) {
              // in the sidebar, under the button row, never under the photo
              final side = tester.getRect(sidebarFinder());
              final first = tester.getRect(
                find.byKey(const ValueKey('hint-1')),
              );
              expect(first.top, greaterThanOrEqualTo(submit.bottom));
              expect(first.left, greaterThanOrEqualTo(side.left));
              expect(first.right, lessThanOrEqualTo(side.right));
              expect(first.left, greaterThanOrEqualTo(photos.last.right));
            }
          }
          expect(photos[1], photos[0], reason: '1 hint: photo unchanged');
          expect(photos[2], photos[0], reason: '3 hints: photo unchanged');
        },
      );
    }

    testWidgets('1920x910: the hints area keeps at least 120 px', (
      tester,
    ) async {
      await open(
        tester,
        size: const Size(1920, 910),
        result: false,
        hints: threeLong,
      );
      final area = tester.getSize(find.byKey(const ValueKey('hints-scroll')));
      expect(area.height, greaterThanOrEqualTo(120));
    });

    testWidgets('1440x800: long hints scroll inside the list, bar visible', (
      tester,
    ) async {
      await open(
        tester,
        size: const Size(1440, 800),
        result: false,
        hints: threeLong,
      );
      await tester.pump();
      expect(innerPosition(tester).maxScrollExtent, greaterThan(0));
      expect(maxScroll(tester), 0);
      final bar = tester.widget<Scrollbar>(find.byType(Scrollbar).last);
      expect(bar.thumbVisibility, isTrue);
    });

    testWidgets('short hints in a tall window: no inner scroll, no bar', (
      tester,
    ) async {
      await open(
        tester,
        size: const Size(1440, 1100),
        result: false,
        hints: [hintCard(1)],
      );
      await tester.pump();
      expect(find.text('Gövde 1'), findsOneWidget);
      expect(innerPosition(tester).maxScrollExtent, 0);
      final bar = tester.widget<Scrollbar>(find.byType(Scrollbar).last);
      expect(bar.thumbVisibility, isFalse);
    });

    testWidgets('keyboard: the list takes focus and the arrows scroll it', (
      tester,
    ) async {
      await open(
        tester,
        size: const Size(1366, 650),
        result: false,
        hints: threeLong,
      );
      await tester.pump();
      final inner = find.byKey(const ValueKey('hints-scroll'));
      Focus.of(tester.element(inner)).requestFocus();
      await tester.pump();
      expect(Focus.of(tester.element(inner)).hasFocus, isTrue);
      expect(innerPosition(tester).pixels, 0);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(innerPosition(tester).pixels, greaterThan(0));
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.pump();
      expect(
        innerPosition(tester).pixels,
        innerPosition(tester).maxScrollExtent,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.home);
      await tester.pump();
      expect(innerPosition(tester).pixels, 0);
    });

    testWidgets('a new hint is shown whole (1366x650), page does not scroll', (
      tester,
    ) async {
      await open(
        tester,
        size: const Size(1366, 650),
        result: false,
        hints: [_mediumHint(1)],
      );
      env.api.reveals
        ..add(
          HintReveal(
            roundId: 'round-1',
            hintsRevealed: 2,
            hint: _mediumHint(2),
          ),
        )
        ..add(
          HintReveal(
            roundId: 'round-1',
            hintsRevealed: 3,
            hint: _mediumHint(3),
          ),
        );
      for (var i = 2; i <= 3; i++) {
        await tester.tap(buttonLabeled('İpucu'));
        for (var k = 0; k < 6; k++) {
          await tester.pump(const Duration(milliseconds: 10));
        }
        final view = tester.getRect(find.byKey(const ValueKey('hints-scroll')));
        final card = tester.getRect(find.byKey(ValueKey('hint-$i')));
        expect(card.top, greaterThanOrEqualTo(view.top - 0.5), reason: '$i');
        expect(card.bottom, lessThanOrEqualTo(view.bottom + 0.5), reason: '$i');
        expect(maxScroll(tester), 0);
      }
      // 3 cards do not fit 650 px: the list scrolls (the page does not)
      expect(innerPosition(tester).maxScrollExtent, greaterThan(0));
      // the previous card's title is not hidden more than needed: card 2 is
      // still (at least partly) in view when card 3 is whole
      final view = tester.getRect(find.byKey(const ValueKey('hints-scroll')));
      final c2 = tester.getRect(find.byKey(const ValueKey('hint-2')));
      expect(c2.bottom, greaterThan(view.top));
    });

    testWidgets('padding under the last card at the end of the list', (
      tester,
    ) async {
      await open(
        tester,
        size: const Size(1366, 650),
        result: false,
        hints: threeLong,
      );
      await tester.pump();
      final inner = find.byKey(const ValueKey('hints-scroll'));
      Focus.of(tester.element(inner)).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.pump();
      final view = tester.getRect(inner);
      final last = tester.getRect(find.byKey(const ValueKey('hint-3')));
      expect(view.bottom - last.bottom, greaterThanOrEqualTo(11));
    });

    testWidgets('1920x910: 3 medium hints fit without any scrolling', (
      tester,
    ) async {
      await open(
        tester,
        size: const Size(1920, 910),
        result: false,
        hints: [_mediumHint(1), _mediumHint(2), _mediumHint(3)],
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(tester.takeException(), isNull);
      expect(maxScroll(tester), 0);
      expect(innerPosition(tester).maxScrollExtent, 0, reason: 'list fits');
      // the photo is the size it has without hints
      final photo = tester.getRect(find.byKey(const ValueKey('photo-round-1')));
      await tester.pumpWidget(const SizedBox());
      await open(tester, size: const Size(1920, 910), result: false);
      expect(
        tester.getRect(find.byKey(const ValueKey('photo-round-1'))),
        photo,
      );
    });

    testWidgets('1920x910: long hints still scroll inside the list only', (
      tester,
    ) async {
      await open(
        tester,
        size: const Size(1920, 910),
        result: false,
        hints: threeLong,
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(maxScroll(tester), 0);
      expect(innerPosition(tester).maxScrollExtent, greaterThan(0));
    });

    testWidgets('the selection summary line is gone', (tester) async {
      await open(
        tester,
        size: const Size(1440, 1000),
        result: false,
        hints: const [],
      );
      expect(find.byKey(const ValueKey('selection-line')), findsNothing);
      expect(find.textContaining('Seçimin'), findsNothing);
    });

    testWidgets('narrow (<900): hints under the buttons in the normal flow, '
        'no inner scroll, no overflow', (tester) async {
      for (final width in [360.0, 400.0, 800.0]) {
        await open(
          tester,
          size: Size(width, 2600),
          result: false,
          hints: threeLong,
        );
        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('hints-scroll')), findsNothing);
        final submit = tester.getRect(buttonLabeled('Tahmini gönder'));
        final first = tester.getRect(find.byKey(const ValueKey('hint-1')));
        final last = tester.getRect(find.byKey(const ValueKey('hint-3')));
        expect(first.top, greaterThanOrEqualTo(submit.bottom));
        expect(last.top, greaterThan(first.top));
        expect(last.right, lessThanOrEqualTo(width));
      }
    });
  });
}
