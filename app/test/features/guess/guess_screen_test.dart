import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/features/guess/mobile/mobile_guess_view.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/game_models.dart';
import 'package:histoguessr/core/api/models/round_models.dart';
import 'package:histoguessr/core/widgets/hint_card_tile.dart';
import 'package:histoguessr/core/widgets/app_button.dart';
import 'package:histoguessr/core/widgets/flap_number.dart';
import 'package:histoguessr/core/widgets/where_map_box.dart';

import '../../helpers/fake_game_api.dart';
import '../../helpers/golden_helpers.dart' show loadGoldenFonts;
import 'guess_test_app.dart';

void main() {
  late GuessTestEnv env;

  setUp(() => env = GuessTestEnv());

  Future<void> openPlaying(
    WidgetTester tester, {
    RoundView? round,
    GameSummary? game,
    Size size = const Size(1440, 1400),
  }) async {
    env.api.startRounds.add(makeStart(round ?? makeRound(), game: game));
    await env.pump(tester, size: size);
  }

  testWidgets('desktop (A12.2): film photo, side cards, disabled submit', (
    tester,
  ) async {
    await openPlaying(
      tester,
      game: makeGame(total: 6404),
      round: makeRound(number: 2),
    );

    expect(find.byKey(const ValueKey('film-frame')), findsOneWidget);
    expect(find.byKey(const ValueKey('year-card')), findsOneWidget);
    expect(find.byKey(const ValueKey('where-card')), findsOneWidget);
    expect(flapText(tester, 'score-flaps'), '6.404'); // thousands separator
    expect(flapText(tester, 'dock-year-flaps'), '1900');
    expect(find.text('Gerçek arşiv fotoğrafı'), findsOneWidget);
    expect(find.text('Ne zaman?'), findsOneWidget);
    expect(find.text('Nerede?'), findsOneWidget);
    expect(isEnabled(tester, 'Tahmin et'), isFalse);
    // the old header and the "Seçimin: …" line are gone
    expect(find.text('Serbest oyun'), findsNothing);
    expect(find.textContaining('Seçimin', findRichText: true), findsNothing);
    // untimed: no time
    expect(find.byKey(const ValueKey('time-chip')), findsNothing);
    // the map hint is written in full
    expect(find.text('Haritaya tıkla, iğneni bırak'), findsOneWidget);
  });

  testWidgets('narrow screen uses the mobile layout (A9.1a)', (tester) async {
    await openPlaying(tester, size: const Size(800, 1200));
    expect(find.byType(MobileGuessView), findsOneWidget);
    expect(find.byKey(const ValueKey('film-frame')), findsNothing);
  });

  testWidgets('dropping a pin enables submit', (tester) async {
    await openPlaying(tester);
    await tester.tap(find.byKey(const ValueKey('fake-map')));
    await tester.pump(const Duration(milliseconds: 10));

    expect(isEnabled(tester, 'Tahmin et'), isTrue);
  });

  testWidgets('submit shows the interim result, next round continues', (
    tester,
  ) async {
    await openPlaying(tester);
    await tester.tap(find.byKey(const ValueKey('fake-map')));
    await tester.pump(const Duration(milliseconds: 10));

    env.api.guessResults.add(makeResult());
    await tester.tap(buttonLabeled('Tahmin et'));
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pump(const Duration(milliseconds: 10));

    expect(find.byKey(const ValueKey('round-score-card')), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(flapText(tester, 'round-score-flaps'), '7.000');
    expect(
      find.textContaining('Galata Köprüsü', findRichText: true),
      findsWidgets,
    );
    expect(find.text('Sonraki tur'), findsOneWidget);

    env.api.startRounds.add(
      makeStart(
        makeRound(id: 'round-2', number: 2),
        game: makeGame(total: 7000, played: 1),
      ),
    );
    await tester.tap(buttonLabeled('Sonraki tur'));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(find.bySemanticsLabel('Tur 2 / 5'), findsOneWidget);
    expect(find.text('Ne zaman?'), findsOneWidget);
  });

  testWidgets('last round shows "Sonuçları gör"; then the finished view', (
    tester,
  ) async {
    await openPlaying(
      tester,
      round: makeRound(id: 'round-5', number: 5),
      game: makeGame(total: 20000, played: 4),
    );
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
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(find.text('Sonuçları gör'), findsOneWidget);

    env.api.startRounds.add(
      makeStart(null, game: makeGame(total: 27000, played: 5)),
    );
    await tester.tap(buttonLabeled('Sonuçları gör'));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(find.text('Oyun bitti'), findsOneWidget);
    expect(find.byKey(const ValueKey('game-over-total')), findsOneWidget);
  });

  group('hints', () {
    testWidgets('button reveals cards in order and disables after 3', (
      tester,
    ) async {
      await openPlaying(tester);
      expect(hintEnabled(tester), isTrue);
      for (var n = 1; n <= 3; n++) {
        env.api.reveals.add(
          HintReveal(roundId: 'round-1', hintsRevealed: n, hint: hintCard(n)),
        );
        await tester.tap(find.byKey(const ValueKey('dock-hint')));
        for (var i = 0; i < 3; i++) {
          await tester.pump(const Duration(milliseconds: 10));
        }
        expect(find.byType(HintCardTile), findsNWidgets(n));
      }
      expect(find.text('Başlık 1'), findsOneWidget);
      expect(find.text('Gövde 3'), findsOneWidget);
      expect(hintEnabled(tester), isFalse);
    });

    testWidgets('already revealed hints come back with the round', (
      tester,
    ) async {
      await openPlaying(tester, round: makeRound(hints: [hintCard(1)]));
      expect(find.byType(HintCardTile), findsOneWidget);
    });

    testWidgets('daily game: no hint button at all', (tester) async {
      env.api.meta = const GameMeta(
        isDaily: true,
        dailyDate: '2026-11-17',
        regionId: null,
      );
      await openPlaying(tester, round: makeRound(hintsAvailable: 0));
      expect(find.byKey(const ValueKey('dock-hint')), findsNothing);
      expect(find.byKey(const ValueKey('hints-panel')), findsNothing);
    });
  });

  testWidgets('timed round shows the time flaps and semantics', (tester) async {
    final handle = tester.ensureSemantics();
    await openPlaying(
      tester,
      round: makeRound(deadline: t0.add(const Duration(seconds: 84))),
    );
    expect(
      tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(const ValueKey('time-chip')),
              matching: find.byType(Text),
            ),
          )
          .data,
      '1:24',
    );
    expect(
      find.bySemanticsLabel('Kalan süre 1 dakika 24 saniye'),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('load error: message + retry', (tester) async {
    env.api.startRounds
      ..add(const NotEnoughImages())
      ..add(makeStart(makeRound()));
    await env.pump(tester);

    expect(find.byKey(const ValueKey('load-error')), findsOneWidget);
    expect(find.text('Tekrar dene'), findsOneWidget);

    await tester.tap(buttonLabeled('Tekrar dene'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(find.text('Ne zaman?'), findsOneWidget);
  });

  testWidgets('hint error shows inline and keeps the screen', (tester) async {
    await openPlaying(tester);
    env.api.reveals.add(const NetworkError());
    await tester.tap(find.byKey(const ValueKey('dock-hint')));
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(find.byKey(const ValueKey('action-error')), findsOneWidget);
    expect(find.text('Ne zaman?'), findsOneWidget);
  });

  testWidgets('English locale uses English texts', (tester) async {
    env = GuessTestEnv(locale: const Locale('en'));
    await openPlaying(tester);
    expect(find.text('When?'), findsOneWidget);
    expect(find.text('Guess'), findsOneWidget);
    expect(find.text('Real archive photo'), findsOneWidget);
  });

  group('countdown pill visibility', () {
    testWidgets('visible while playing, hidden in result and finished', (
      tester,
    ) async {
      final deadline = t0.add(const Duration(seconds: 84));
      await openPlaying(
        tester,
        round: makeRound(id: 'round-5', number: 5, deadline: deadline),
        game: makeGame(total: 20000, played: 4),
      );
      expect(find.byKey(const ValueKey('time-chip')), findsOneWidget);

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
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(find.byKey(const ValueKey('round-score-card')), findsOneWidget);
      expect(find.byKey(const ValueKey('time-chip')), findsNothing);
      expect(find.text('00:00'), findsNothing);
      // A12.3: no distance pill on the small result map; the distance is
      // next to the "Konum" title.
      expect(env.probe.lastConfig!.overlay.distanceLabel, isNull);
      expect(find.text('321 km uzakta'), findsOneWidget);

      await tester.tap(buttonLabeled('Sonuçları gör'));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(find.text('Oyun bitti'), findsOneWidget);
      expect(find.byKey(const ValueKey('action-error')), findsNothing);
      expect(find.text('Bu oyun bitti.'), findsNothing);
      expect(find.byKey(const ValueKey('time-chip')), findsNothing);
    });
  });

  group('fits the window without scrolling (A12.2)', () {
    setUpAll(loadGoldenFonts);

    for (final size in const [
      Size(900, 500),
      Size(1024, 768),
      Size(1366, 650),
      Size(1440, 900),
      Size(1920, 910),
    ]) {
      for (final lang in ['tr', 'en']) {
        testWidgets('${size.width.toInt()}x${size.height.toInt()} ($lang)', (
          tester,
        ) async {
          env = GuessTestEnv(locale: Locale(lang));
          await openPlaying(
            tester,
            size: size,
            round: makeRound(
              deadline: t0.add(const Duration(seconds: 84)),
              hints: [hintCard(1), hintCard(2)],
            ),
          );
          expect(tester.takeException(), isNull);
          expect(
            find.byType(Scrollable).evaluate().where(_pageScrolls),
            isEmpty,
          );
          // "Tahmin et" at the bottom of the side column, fully visible
          final submit = tester.getRect(
            find.byKey(const ValueKey('dock-submit')),
          );
          expect(submit.bottom, closeTo(size.height - 18, 0.5));
          // the map keeps at least 120 px, above the action row
          final map = tester.getRect(find.byKey(const ValueKey('fake-map')));
          expect(map.height, greaterThanOrEqualTo(120));
          expect(map.bottom, lessThanOrEqualTo(submit.top));
          expect(find.byType(WhereMapBox), findsOneWidget);
          // the photo frame and the side column fill the window height
          final frame = tester.getRect(
            find.byKey(const ValueKey('photo-frame')),
          );
          expect(frame.bottom, lessThanOrEqualTo(size.height));
          expect(
            find.byKey(const ValueKey('film-perforations')),
            size.height >= 600 ? findsWidgets : findsNothing,
          );
        });
      }
    }
  });

  group('after a manual submit the clock is irrelevant (real ticker)', () {
    for (final last in [true, false]) {
      testWidgets(last ? 'last round' : 'middle round', (tester) async {
        env = GuessTestEnv(realTicker: true);
        final number = last ? 5 : 2;
        final id = 'round-$number';
        final deadline = t0.add(const Duration(seconds: 90));
        env.api.startRounds.add(
          makeStart(
            makeRound(id: id, number: number, deadline: deadline),
            game: makeGame(total: 8000, played: number - 1),
          ),
        );
        await env.pump(tester);
        expect(
          tester
              .widget<Text>(
                find.descendant(
                  of: find.byKey(const ValueKey('time-chip')),
                  matching: find.byType(Text),
                ),
              )
              .data,
          '1:30',
        );

        // Player drops a pin and submits by hand, 10 s in.
        env.clock.advance(const Duration(seconds: 10));
        await tester.pump(const Duration(seconds: 10));
        await tester.tap(find.byKey(const ValueKey('fake-map')));
        await tester.pump(const Duration(milliseconds: 10));
        env.api.guessResults.add(
          makeResult(
            roundId: id,
            number: number,
            game: makeGame(
              total: 15000,
              played: number,
              status: last ? 'completed' : 'in_progress',
            ),
          ),
        );
        await tester.tap(buttonLabeled('Tahmin et'));
        for (var i = 0; i < 4; i++) {
          env.clock.advance(const Duration(milliseconds: 10));
          await tester.pump(const Duration(milliseconds: 10));
        }
        expect(find.byKey(const ValueKey('round-score-card')), findsOneWidget);
        expect(find.byKey(const ValueKey('time-chip')), findsNothing);

        final callsAfterResult = env.api.calls.length;

        // Minutes pass: deadline + grace long gone, ticker would fire a lot.
        for (var i = 0; i < 40; i++) {
          env.clock.advance(const Duration(seconds: 10));
          await tester.pump(const Duration(seconds: 10));
        }

        expect(env.api.calls.length, callsAfterResult, reason: 'no extra RPC');
        expect(env.api.submits.length, 1);
        expect(find.byKey(const ValueKey('action-error')), findsNothing);
        expect(find.text('Bu oyun bitti.'), findsNothing);
        expect(find.text('00:00'), findsNothing);
        expect(find.byKey(const ValueKey('round-score-card')), findsOneWidget);

        // Moving on never shows the game_finished error either.
        if (last) {
          await tester.tap(buttonLabeled('Sonuçları gör'));
          for (var i = 0; i < 4; i++) {
            await tester.pump(const Duration(milliseconds: 10));
          }
          expect(find.text('Oyun bitti'), findsOneWidget);
          expect(find.text('Bu oyun bitti.'), findsNothing);
          expect(
            env.api.calls.where((c) => c == 'startRound').length,
            1,
            reason: 'finishing makes no start_round call',
          );
        }
      });
    }
  });

  group('narrow screens: no overflow', () {
    // Real fonts: the default test font (Ahem) is far wider than Barlow.
    setUpAll(loadGoldenFonts);

    for (final width in [360.0, 400.0]) {
      for (final daily in [true, false]) {
        testWidgets('${width.toInt()} px ${daily ? 'daily' : 'free'}: '
            'guess and result', (tester) async {
          env.api.meta = GameMeta(
            isDaily: daily,
            dailyDate: daily ? '2026-11-17' : null,
            regionId: null,
          );
          await openPlaying(
            tester,
            size: Size(width, 780),
            round: makeRound(
              deadline: t0.add(const Duration(seconds: 84)),
              hintsAvailable: daily ? 0 : 3,
              hints: daily ? const [] : [hintCard(1)],
            ),
            game: makeGame(total: 31000, played: 1),
          );
          // Flutter reports a RenderFlex overflow as a test exception.
          expect(tester.takeException(), isNull);
          expect(find.text('1:24'), findsOneWidget);

          await tester.tap(find.text('Nerede?'));
          await tester.pump(const Duration(milliseconds: 10));
          await tester.tap(find.byKey(const ValueKey('fake-map')));
          await tester.pump(const Duration(milliseconds: 10));
          env.api.guessResults.add(makeResult());
          await tester.tap(find.text('Tahmin et'));
          for (var i = 0; i < 4; i++) {
            await tester.pump(const Duration(milliseconds: 10));
          }
          expect(
            find.byKey(const ValueKey('round-score-flaps')),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}

String flapText(WidgetTester tester, String key) =>
    tester.widget<FlapNumber>(find.byKey(ValueKey(key))).text;

bool hintEnabled(WidgetTester tester) =>
    tester
        .widget<AppButton>(find.byKey(const ValueKey('dock-hint')))
        .onPressed !=
    null;

/// A scrollable that scrolls the whole page (vertical, bigger than 0 extent
/// and not inside the hints panel or the map).
bool _pageScrolls(Element e) {
  final state = (e as StatefulElement).state as ScrollableState;
  final p = state.position;
  if (p.axis != Axis.vertical || p.maxScrollExtent == 0) return false;
  var inside = false;
  e.visitAncestorElements((a) {
    final k = a.widget.key;
    if (k == const ValueKey('hints-panel')) {
      inside = true;
      return false;
    }
    return true;
  });
  return !inside;
}
