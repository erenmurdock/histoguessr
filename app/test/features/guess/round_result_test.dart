import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/guess_models.dart';
import 'package:histoguessr/core/map/geo_point.dart';
import 'package:histoguessr/core/map/nearest_place.dart';
import 'package:histoguessr/core/widgets/app_button.dart';
import 'package:histoguessr/core/widgets/info_pill.dart';
import 'package:histoguessr/core/widgets/round_result_cards.dart';

import '../../helpers/fake_game_api.dart';
import '../../helpers/golden_helpers.dart' show loadGoldenFonts;
import 'guess_test_app.dart';

const _score = ValueKey('round-score');

Future<void> _pumpFrames(WidgetTester tester, [int n = 4]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
}

String _scoreText(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(_score)).data!;

void main() {
  late GuessTestEnv env;

  setUp(() => env = GuessTestEnv());

  /// Opens a round, drops a pin, submits [result] and stops right after the
  /// result appeared (the animation has barely started).
  Future<void> reachResult(
    WidgetTester tester,
    GuessResult result, {
    Size size = const Size(1440, 1400),
    RoundStartSetup? round,
    bool pin = true,
  }) async {
    env.api.startRounds.add(
      makeStart(
        round?.round ?? makeRound(),
        game: round?.game ?? makeGame(total: 6000, played: 0),
      ),
    );
    await env.pump(tester, size: size);
    if (pin) {
      await tester.tap(find.byKey(const ValueKey('fake-map')));
      await tester.pump(const Duration(milliseconds: 10));
    }
    env.api.guessResults.add(result);
    await tester.tap(
      buttonLabeled(
        env.locale.languageCode == 'en' ? 'Submit guess' : 'Tahmini gönder',
      ),
    );
    await _pumpFrames(tester);
  }

  Future<void> finishAnimation(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 50));
  }

  group('content', () {
    testWidgets('normal result: answer on the photo, three cards, next', (
      tester,
    ) async {
      await reachResult(tester, makeResult());
      await finishAnimation(tester);

      expect(find.text('DOĞRU CEVAP'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('answer-headline'))).data,
        'Galata Köprüsü · MS 1905',
      );
      expect(_scoreText(tester), '7.000');
      expect(find.text('/ 10.000 puan'), findsOneWidget);
      expect(find.text('Bu tur'), findsOneWidget);
      expect(find.text('4.000 / 5.000'), findsOneWidget);
      expect(find.text('3.000 / 5.000'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('year-summary'))).data,
        '5 yıl fark. Yakın dönemlerde tolerans daha dar tutulur.',
      );
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('distance-summary')))
            .data,
        'Tahminin doğru konumdan yaklaşık 321 km uzakta.',
      );
      expect(find.byKey(const ValueKey('timeline-guess')), findsOneWidget);
      expect(find.byKey(const ValueKey('timeline-actual')), findsOneWidget);
      expect(find.byKey(const ValueKey('timeline-band')), findsNothing);
      expect(buttonLabeled('Sonraki tur'), findsOneWidget);
      expect(find.text('Süre doldu'), findsNothing);
    });

    testWidgets('header: "Tur 1 / 5 tamamlandı", total and the gain pill', (
      tester,
    ) async {
      await reachResult(
        tester,
        makeResult(game: makeGame(total: 13600, played: 1)),
      );
      await finishAnimation(tester);

      expect(find.text('Tur 1 / 5 tamamlandı'), findsOneWidget);
      expect(find.text('13.600'), findsOneWidget);
      final gain = find.byKey(const ValueKey('score-gain'));
      expect(tester.widget<Text>(gain).data, '+7.000');
      // no countdown pill in the result
      expect(
        find
            .byType(InfoPill)
            .evaluate()
            .where((e) => (e.widget as InfoPill).highlighted),
        isEmpty,
      );
    });

    testWidgets('gain pill is hidden when the round gave 0 points', (
      tester,
    ) async {
      await reachResult(
        tester,
        makeResult(
          yearScore: 0,
          locationScore: 0,
          game: makeGame(total: 6000, played: 1),
        ),
      );
      await finishAnimation(tester);
      expect(_scoreText(tester), '0');
      expect(find.byKey(const ValueKey('score-gain')), findsNothing);
    });

    testWidgets('exact hit', (tester) async {
      await reachResult(tester, makeResult(guessYear: 1905));
      await finishAnimation(tester);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('year-summary'))).data,
        startsWith('Tam isabet!'),
      );
    });

    testWidgets('answer is a range: band, range text, "in range"', (
      tester,
    ) async {
      await reachResult(
        tester,
        makeResult(guessYear: 1905, yearMin: 1900, yearMax: 1910),
      );
      await finishAnimation(tester);
      expect(find.byKey(const ValueKey('timeline-band')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('answer-headline'))).data,
        'Galata Köprüsü · MS 1900 – MS 1910',
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('year-summary'))).data,
        startsWith('Doğru aralıktasın.'),
      );
    });

    testWidgets('BC years: "MÖ", no recent-period note', (tester) async {
      await reachResult(
        tester,
        makeResult(guessYear: -300, yearMin: -330, yearMax: -330),
      );
      await finishAnimation(tester);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('answer-headline'))).data,
        'Galata Köprüsü · MÖ 331',
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('year-summary'))).data,
        '30 yıl fark.',
      );
      expect(
        find.text('MÖ 301'),
        findsOneWidget,
      ); // guess year under the marker
    });

    testWidgets('1 year off uses the singular', (tester) async {
      await reachResult(tester, makeResult(guessYear: 1904, yearMin: 1905));
      await finishAnimation(tester);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('year-summary'))).data,
        startsWith('1 yıl fark.'),
      );
    });

    testWidgets('time ran out: no guess, no distance, no gain', (tester) async {
      await reachResult(tester, makeResult(timedOut: true));
      await finishAnimation(tester);

      expect(find.textContaining('Tahmin yapılmadı.'), findsNWidgets(2));
      expect(find.byKey(const ValueKey('timeline-guess')), findsNothing);
      expect(find.byKey(const ValueKey('timeline-actual')), findsOneWidget);
      expect(find.byKey(const ValueKey('score-gain')), findsNothing);
      final overlay = env.probe.lastConfig!.overlay;
      expect(overlay.guess, isNull);
      expect(overlay.distanceLabel, isNull);
      expect(overlay.linePath, isNull);
      expect(overlay.correct, const GeoPoint(41, 29));
    });

    testWidgets('hint penalty line only when hints were used', (tester) async {
      await reachResult(tester, makeResult(hintPenalty: 1000));
      await finishAnimation(tester);
      expect(find.text('İpucu cezası −1.000'), findsOneWidget);
      expect(_scoreText(tester), '6.000');
    });

    testWidgets('no penalty line without hints', (tester) async {
      await reachResult(tester, makeResult());
      await finishAnimation(tester);
      expect(find.byKey(const ValueKey('hint-penalty')), findsNothing);
    });

    testWidgets('source and license line only when there is data', (
      tester,
    ) async {
      await reachResult(
        tester,
        makeResult(author: 'Ara Güler', license: 'CC BY-SA 4.0'),
      );
      await finishAnimation(tester);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('answer-source'))).data,
        'Kaynak: Ara Güler · CC BY-SA 4.0',
      );
    });

    testWidgets('no source line without data', (tester) async {
      await reachResult(tester, makeResult());
      await finishAnimation(tester);
      expect(find.byKey(const ValueKey('answer-source')), findsNothing);
    });

    testWidgets('hints card: revealed hints only, none = no card', (
      tester,
    ) async {
      await reachResult(
        tester,
        makeResult(),
        round: RoundStartSetup(
          round: makeRound(hints: [hintCard(1), hintCard(2)]),
        ),
      );
      await finishAnimation(tester);
      expect(find.text('Bu karedeki ipuçları'), findsOneWidget);
      expect(find.byKey(const ValueKey('result-hint-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('result-hint-2')), findsOneWidget);
      expect(find.byKey(const ValueKey('result-hint-3')), findsNothing);
      expect(find.text('Başlık 2'), findsOneWidget);
    });

    testWidgets('no hints = no hints card', (tester) async {
      await reachResult(tester, makeResult());
      await finishAnimation(tester);
      expect(find.text('Bu karedeki ipuçları'), findsNothing);
    });

    testWidgets('English texts', (tester) async {
      env = GuessTestEnv(locale: const Locale('en'));
      await reachResult(tester, makeResult(guessYear: 1904, yearMin: 1905));
      await finishAnimation(tester);
      expect(find.text('CORRECT ANSWER'), findsOneWidget);
      expect(find.text('Round 1 / 5 complete'), findsOneWidget);
      expect(buttonLabeled('Next round'), findsOneWidget);
      expect(find.text('4,000 / 5,000'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('year-summary'))).data,
        startsWith('1 year off.'),
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('answer-headline'))).data,
        'Galata Bridge · AD 1905',
      );
    });
  });

  group('last round and moving on', () {
    testWidgets('last round: "Sonuçları gör" leads to the finished view', (
      tester,
    ) async {
      await reachResult(
        tester,
        makeResult(
          roundId: 'round-5',
          number: 5,
          game: makeGame(total: 27000, played: 5, status: 'completed'),
        ),
        round: RoundStartSetup(
          round: makeRound(id: 'round-5', number: 5),
          game: makeGame(total: 20000, played: 4),
        ),
      );
      await finishAnimation(tester);
      expect(buttonLabeled('Sonuçları gör'), findsOneWidget);
      expect(buttonLabeled('Sonraki tur'), findsNothing);
      await tester.tap(buttonLabeled('Sonuçları gör'));
      await _pumpFrames(tester);
      expect(find.text('Oyun bitti'), findsOneWidget);
      expect(
        env.api.calls.where((c) => c == 'startRound').length,
        1,
        reason: 'finishing makes no start_round call',
      );
    });

    testWidgets('next round resets the map and leaves the result', (
      tester,
    ) async {
      await reachResult(tester, makeResult());
      await finishAnimation(tester);
      env.api.startRounds.add(
        makeStart(
          makeRound(id: 'round-2', number: 2),
          game: makeGame(total: 7000, played: 1),
        ),
      );
      await tester.tap(buttonLabeled('Sonraki tur'));
      await _pumpFrames(tester, 6);
      expect(find.text('Ne zaman?'), findsOneWidget);
      expect(find.byKey(_score), findsNothing);
      expect(env.probe.lastConfig!.overlay.isResult, isFalse);
    });

    testWidgets('round closed by the server: simple fallback, no answer', (
      tester,
    ) async {
      env.api.startRounds.add(makeStart(makeRound()));
      await env.pump(tester);
      await tester.tap(find.byKey(const ValueKey('fake-map')));
      await tester.pump(const Duration(milliseconds: 10));
      env.api.guessResults.add(const RoundAlreadyGuessed());
      env.api.startRounds.add(
        makeStart(
          makeRound(id: 'round-2', number: 2),
          game: makeGame(total: 0, played: 1),
        ),
      );
      await tester.tap(buttonLabeled('Tahmini gönder'));
      await _pumpFrames(tester, 8);

      expect(find.text('Süre doldu'), findsOneWidget);
      expect(find.byKey(_score), findsNothing);
      expect(find.text('DOĞRU CEVAP'), findsNothing);
      expect(buttonLabeled('Sonraki tur'), findsOneWidget);
    });
  });

  group('animation', () {
    testWidgets(
      'line grows 0 -> 1, then the answer pin appears; score counts',
      (tester) async {
        await reachResult(tester, makeResult());
        expect(env.probe.lineProgress, lessThan(0.2));
        expect(env.probe.revealProgress, 0);
        expect(_scoreText(tester), isNot('7.000'));

        await tester.pump(const Duration(milliseconds: 500));
        expect(env.probe.lineProgress, inExclusiveRange(0, 1));
        expect(env.probe.revealProgress, 0);

        await tester.pump(const Duration(milliseconds: 700));
        expect(env.probe.lineProgress, closeTo(1, 1e-9));
        expect(env.probe.revealProgress, lessThan(1));

        await finishAnimation(tester);
        expect(env.probe.lineProgress, 1);
        expect(env.probe.revealProgress, 1);
        expect(_scoreText(tester), '7.000');
      },
    );

    testWidgets('the score never overshoots while counting', (tester) async {
      await reachResult(tester, makeResult());
      var last = -1;
      for (var i = 0; i < 50; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        final value = int.parse(_scoreText(tester).replaceAll('.', ''));
        expect(value, inInclusiveRange(last, 7000));
        last = value;
      }
    });

    testWidgets('reduced motion: everything is final at once', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );

      await reachResult(tester, makeResult());
      expect(env.probe.lineProgress, 1);
      expect(env.probe.revealProgress, 1);
      expect(_scoreText(tester), '7.000');
    });
  });

  group('map labels', () {
    testWidgets('overlay carries the line, the distance and the captions', (
      tester,
    ) async {
      await reachResult(tester, makeResult());
      await finishAnimation(tester);
      final o = env.probe.lastConfig!.overlay;
      expect(o.isResult, isTrue);
      expect(o.guess, const GeoPoint(39, 35));
      expect(o.linePath, hasLength(2)); // a straight screen line
      expect(o.distanceLabel, '≈ 321 km');
      expect(o.correctLabel, 'Gerçek · İstanbul'); // server's place label
      expect(o.guessLabel, 'Tahminin'); // no place found on the map
      expect(env.probe.lastConfig!.tapEnabled, isFalse);
    });

    testWidgets('a place farther away reads "En yakın: …"', (tester) async {
      env.probe.candidates = const [
        PlaceCandidate(
          point: GeoPoint(37.5, 33),
          placeClass: PlaceClass.city,
          name: 'Konya',
        ),
      ];
      await reachResult(tester, makeResult());
      await finishAnimation(tester);
      expect(
        env.probe.lastConfig!.overlay.guessLabel,
        'Tahminin · En yakın: Konya',
      );
    });

    testWidgets('the lookup is retried when the map has no label yet', (
      tester,
    ) async {
      env = GuessTestEnv(placeRetries: 2);
      await reachResult(tester, makeResult());
      await finishAnimation(tester);
      expect(env.probe.lastConfig!.overlay.guessLabel, 'Tahminin');
      expect(env.probe.placeQueries, isNotEmpty);

      env.probe.candidates = const [
        PlaceCandidate(
          point: GeoPoint(39.01, 35.01),
          placeClass: PlaceClass.city,
          name: 'Yozgat',
        ),
      ];
      await tester.pump(const Duration(milliseconds: 1300));
      await tester.pump(const Duration(milliseconds: 50));
      expect(
        env.probe.lastConfig!.overlay.guessLabel,
        'Tahminin · Yozgat civarı',
      );
    });

    testWidgets('the place is looked up for the guess point', (tester) async {
      await reachResult(tester, makeResult());
      await finishAnimation(tester);
      expect(env.probe.placeQueries, contains(const GeoPoint(39, 35)));
    });

    testWidgets('guess caption names the nearest map place', (tester) async {
      env.probe.candidates = const [
        PlaceCandidate(
          point: GeoPoint(39.01, 35.01),
          placeClass: PlaceClass.city,
          name: 'Yozgat',
        ),
      ];
      await reachResult(tester, makeResult());
      await finishAnimation(tester);
      expect(
        env.probe.lastConfig!.overlay.guessLabel,
        'Tahminin · Yozgat civarı',
      );
    });
  });

  group('keyboard and accessibility', () {
    testWidgets('focus moves to "Sonraki tur"', (tester) async {
      await reachResult(tester, makeResult());
      await finishAnimation(tester);
      final button = tester.widget<AppButton>(buttonLabeled('Sonraki tur'));
      expect(button.focusNode, isNotNull);
      expect(button.focusNode!.hasFocus, isTrue);

      // Enter activates it.
      env.api.startRounds.add(
        makeStart(
          makeRound(id: 'round-2', number: 2),
          game: makeGame(total: 7000, played: 1),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _pumpFrames(tester, 6);
      expect(find.text('Ne zaman?'), findsOneWidget);
    });

    testWidgets('semantics summary of the round', (tester) async {
      final handle = tester.ensureSemantics();
      await reachResult(tester, makeResult());
      await finishAnimation(tester);
      expect(
        find.bySemanticsLabel(
          'Bu tur 7.000 puan; zaman 4.000, konum 3.000; '
          'tahminin 321 km uzakta. 5 yıl fark. '
          'Yakın dönemlerde tolerans daha dar tutulur.',
        ),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('semantics summary without a guess', (tester) async {
      final handle = tester.ensureSemantics();
      await reachResult(tester, makeResult(timedOut: true));
      await finishAnimation(tester);
      expect(
        find.bySemanticsLabel(
          'Bu tur 0 puan; zaman 0, konum 0; tahmin yapılmadı.',
        ),
        findsOneWidget,
      );
      handle.dispose();
    });
  });

  group('layouts: no overflow', () {
    setUpAll(loadGoldenFonts);

    for (final width in [360.0, 400.0, 800.0]) {
      testWidgets('${width.toInt()} px, long texts, 3 hints', (tester) async {
        await reachResult(
          tester,
          makeResult(
            yearMin: 1900,
            yearMax: 1930,
            guessYear: 1890,
            author: 'Çok Uzun Bir Fotoğrafçı Adı Soyadı',
            license: 'CC BY-SA 4.0',
            titleTr: 'Galata Köprüsü ve Eminönü Meydanı, Haliç Manzarası',
            hintPenalty: 1500,
          ),
          size: Size(width, 3000),
          round: RoundStartSetup(
            round: makeRound(hints: [hintCard(1), hintCard(2), hintCard(3)]),
          ),
        );
        await finishAnimation(tester);
        expect(tester.takeException(), isNull);
        expect(find.byKey(_score), findsOneWidget);
        expect(find.byType(TimelineBar), findsOneWidget);
      });
    }

    testWidgets('narrow: hints card is a single column', (tester) async {
      await reachResult(
        tester,
        makeResult(),
        size: const Size(400, 3000),
        round: RoundStartSetup(
          round: makeRound(hints: [hintCard(1), hintCard(2), hintCard(3)]),
        ),
      );
      await finishAnimation(tester);
      final a = tester.getTopLeft(find.byKey(const ValueKey('result-hint-1')));
      final b = tester.getTopLeft(find.byKey(const ValueKey('result-hint-2')));
      expect(b.dx, a.dx);
      expect(b.dy, greaterThan(a.dy));
    });

    testWidgets('wide: hints are in three columns', (tester) async {
      await reachResult(
        tester,
        makeResult(),
        size: const Size(1440, 1400),
        round: RoundStartSetup(
          round: makeRound(hints: [hintCard(1), hintCard(2), hintCard(3)]),
        ),
      );
      await finishAnimation(tester);
      final a = tester.getTopLeft(find.byKey(const ValueKey('result-hint-1')));
      final b = tester.getTopLeft(find.byKey(const ValueKey('result-hint-2')));
      final c = tester.getTopLeft(find.byKey(const ValueKey('result-hint-3')));
      expect(b.dy, a.dy);
      expect(c.dy, a.dy);
      expect(c.dx, greaterThan(b.dx));
    });

    for (final size in const [Size(1920, 900), Size(1440, 900)]) {
      testWidgets('${size.width.toInt()}x${size.height.toInt()}: no overflow, '
          'photo keeps 3:2', (tester) async {
        await reachResult(tester, makeResult(), size: size);
        await finishAnimation(tester);
        expect(tester.takeException(), isNull);
        final photo = tester.getSize(
          find.byKey(const ValueKey('photo-round-1')),
        );
        expect(photo.width / photo.height, closeTo(1.5, 0.02));
      });
    }
  });
}

/// Optional round / game of the first `start_round`.
class RoundStartSetup {
  const RoundStartSetup({required this.round, this.game});

  final dynamic round;
  final dynamic game;
}
