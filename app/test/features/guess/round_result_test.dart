import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/guess_models.dart';
import 'package:histoguessr/core/map/geo_point.dart';
import 'package:histoguessr/core/map/nearest_place.dart';
import 'package:histoguessr/core/widgets/app_button.dart';
import 'package:histoguessr/core/widgets/flap_number.dart';

import '../../helpers/fake_game_api.dart';
import '../../helpers/golden_helpers.dart' show loadGoldenFonts;
import 'guess_test_app.dart';

const _score = ValueKey('round-score-flaps');

Future<void> _pumpFrames(WidgetTester tester, [int n = 4]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
}

String _scoreText(WidgetTester tester) =>
    tester.widget<FlapNumber>(find.byKey(_score)).text;

String _keyText(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(ValueKey(key))).data!;

/// The answer card's "place · years" line (A12.3: the years are one
/// unbreakable piece inside the rich text).
String _answerTitle(WidgetTester tester) {
  final years = _keyText(tester, 'answer-years');
  final rich = tester.widget<Text>(
    find.descendant(
      of: find.byKey(const ValueKey('answer-title')),
      matching: find.byWidgetPredicate((w) => w is Text && w.data == null),
    ),
  );
  final place = rich.textSpan!.toPlainText().replaceAll('\uFFFC', '');
  return '$place$years';
}

/// Opens the enlarged map (place names and the distance pill, A12.3).
Future<void> _enlargeMap(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('map-enlarge')));
  await tester.pump(const Duration(milliseconds: 400));
}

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
      buttonLabeled(env.locale.languageCode == 'en' ? 'Guess' : 'Tahmin et'),
    );
    await _pumpFrames(tester);
  }

  Future<void> finishAnimation(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 50));
  }

  group('content', () {
    testWidgets('normal result: answer card on the photo, side cards, next', (
      tester,
    ) async {
      await reachResult(tester, makeResult());
      await finishAnimation(tester);

      expect(find.text('Doğru cevap · İstanbul'), findsOneWidget);
      expect(_answerTitle(tester), 'Galata Köprüsü · 1905');
      expect(_scoreText(tester), '7.000');
      expect(find.text('/ 10.000 puan'), findsOneWidget);
      expect(find.text('4.000 / 5.000'), findsOneWidget);
      expect(find.text('3.000 / 5.000'), findsOneWidget);
      expect(_keyText(tester, 'year-verdict'), '5 yıl fark');
      expect(find.byKey(const ValueKey('timeline-guess')), findsOneWidget);
      expect(find.byKey(const ValueKey('timeline-actual')), findsOneWidget);
      expect(find.byKey(const ValueKey('timeline-band')), findsNothing);
      expect(buttonLabeled('Sonraki tur'), findsOneWidget);
      expect(find.text('Süre doldu'), findsNothing);
      // the answer card sits inside the photo, at its bottom-left
      final card = tester.getRect(find.byKey(const ValueKey('answer-card')));
      final photo = tester.getRect(find.byKey(const ValueKey('photo-frame')));
      expect(card.left, closeTo(photo.left + 24, 0.5));
      expect(card.bottom, closeTo(photo.bottom - 24, 0.5));
      expect(card.width, lessThanOrEqualTo(460));
      // photo buttons move to the top-right in the result
      final controls = tester.getRect(
        find.byKey(const ValueKey('photo-controls')),
      );
      expect(controls.right, closeTo(photo.right - 24, 0.5));
      expect(controls.top, lessThan(photo.top + 100));
    });

    testWidgets('a title that ends with the year: the year shows once', (
      tester,
    ) async {
      await reachResult(
        tester,
        makeResult(
          titleTr: "Rio de Janeiro'da açık tramvay, 1962",
          yearMin: 1962,
          yearMax: 1962,
          guessYear: 1960,
        ),
      );
      await finishAnimation(tester);
      expect(_answerTitle(tester), "Rio de Janeiro'da açık tramvay · 1962");
    });

    testWidgets('a title that names the year anywhere: the year shows once', (
      tester,
    ) async {
      const title = "1889 Paris Dünya Fuarı'nda Eyfel Kulesi";
      await reachResult(
        tester,
        makeResult(
          titleTr: title,
          yearMin: 1889,
          yearMax: 1889,
          guessYear: 1900,
        ),
      );
      await finishAnimation(tester);
      expect(find.text(title), findsOneWidget);
      expect(find.byKey(const ValueKey('answer-years')), findsNothing);
    });

    testWidgets('status card: total score, the round box done, no time', (
      tester,
    ) async {
      await reachResult(
        tester,
        makeResult(game: makeGame(total: 13600, played: 1)),
      );
      await finishAnimation(tester);
      expect(
        tester
            .widget<FlapNumber>(find.byKey(const ValueKey('score-flaps')))
            .text,
        '13.600',
      );
      expect(find.byKey(const ValueKey('time-chip')), findsNothing);
    });

    testWidgets('exact hit', (tester) async {
      await reachResult(tester, makeResult(guessYear: 1905));
      await finishAnimation(tester);
      expect(_keyText(tester, 'year-verdict'), startsWith('Tam isabet'));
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
      expect(_answerTitle(tester), 'Galata Köprüsü · 1900–1910');
      expect(_keyText(tester, 'year-verdict'), 'Aralıkta');
    });

    testWidgets('BC years: "MÖ", no recent-period note', (tester) async {
      await reachResult(
        tester,
        makeResult(guessYear: -300, yearMin: -330, yearMax: -330),
      );
      await finishAnimation(tester);
      expect(_answerTitle(tester), 'Galata Köprüsü · MÖ\u00A0331');
      expect(_keyText(tester, 'year-verdict'), '30 yıl fark');
      expect(
        find.text('MÖ\u00A0301'),
        findsOneWidget,
      ); // guess year under the marker
    });

    testWidgets('1 year off uses the singular', (tester) async {
      await reachResult(tester, makeResult(guessYear: 1904, yearMin: 1905));
      await finishAnimation(tester);
      expect(_keyText(tester, 'year-verdict'), startsWith('1 yıl fark'));
    });

    testWidgets('time ran out: no guess, no distance', (tester) async {
      await reachResult(tester, makeResult(timedOut: true));
      await finishAnimation(tester);

      expect(_keyText(tester, 'year-verdict'), 'Tahmin yok');
      expect(find.byKey(const ValueKey('timeline-guess')), findsNothing);
      expect(find.byKey(const ValueKey('timeline-actual')), findsOneWidget);
      final overlay = env.probe.lastConfig!.overlay;
      expect(overlay.guess, isNull);
      expect(overlay.distanceLabel, isNull);
      expect(overlay.linePath, isNull);
      expect(overlay.correct, const GeoPoint(41, 29));
    });

    testWidgets('hint penalty line only when hints were used', (tester) async {
      await reachResult(tester, makeResult(hintPenalty: 1000));
      await finishAnimation(tester);
      expect(_keyText(tester, 'round-hint-penalty'), 'İpucu −1.000');
      expect(_scoreText(tester), '6.000');
    });

    testWidgets('no penalty line without hints', (tester) async {
      await reachResult(tester, makeResult());
      await finishAnimation(tester);
      expect(find.byKey(const ValueKey('round-hint-penalty')), findsNothing);
    });

    testWidgets('source and license line only when there is data', (
      tester,
    ) async {
      await reachResult(
        tester,
        makeResult(author: 'Ara Güler', license: 'CC BY-SA 4.0'),
      );
      await finishAnimation(tester);
      expect(find.text('Kaynak: Ara Güler · CC BY-SA 4.0'), findsOneWidget);
    });

    testWidgets('no source line without data', (tester) async {
      await reachResult(tester, makeResult());
      await finishAnimation(tester);
      expect(find.textContaining('Kaynak:'), findsNothing);
    });

    testWidgets('"İpuçları" opens the revealed hints over the photo', (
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
      expect(find.text('Başlık 1'), findsNothing, reason: 'closed at first');
      await tester.tap(find.byKey(const ValueKey('answer-hints-button')));
      await tester.pump();
      expect(find.byKey(const ValueKey('hints-panel')), findsOneWidget);
      expect(find.text('Başlık 1'), findsOneWidget);
      expect(find.text('Başlık 2'), findsOneWidget);
      expect(find.text('Başlık 3'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('answer-hints-button')));
      await tester.pump();
      expect(find.text('Başlık 1'), findsNothing);
    });

    testWidgets('no hints = no "İpuçları" button', (tester) async {
      await reachResult(tester, makeResult());
      await finishAnimation(tester);
      expect(find.byKey(const ValueKey('answer-hints-button')), findsNothing);
    });

    testWidgets('English texts', (tester) async {
      env = GuessTestEnv(locale: const Locale('en'));
      await reachResult(tester, makeResult(guessYear: 1904, yearMin: 1905));
      await finishAnimation(tester);
      expect(find.text('Correct answer · Istanbul'), findsOneWidget);
      expect(buttonLabeled('Next round'), findsOneWidget);
      expect(find.text('4,000 / 5,000'), findsOneWidget);
      expect(_keyText(tester, 'year-verdict'), startsWith('1 year off'));
      expect(_answerTitle(tester), 'Galata Bridge · 1905');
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

    testWidgets('round closed by the server: "Süre doldu" card, no answer', (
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
      await tester.tap(buttonLabeled('Tahmin et'));
      await _pumpFrames(tester, 8);

      expect(find.text('Süre doldu'), findsOneWidget);
      expect(find.byKey(const ValueKey('timed-out-card')), findsOneWidget);
      expect(_scoreText(tester), '0');
      expect(find.byKey(const ValueKey('answer-card')), findsNothing);
      expect(find.byKey(const ValueKey('film-frame')), findsOneWidget);
      expect(buttonLabeled('Sonraki tur'), findsOneWidget);
    });
  });

  group('animation', () {
    testWidgets('line grows 0 -> 1, then the answer pin appears', (
      tester,
    ) async {
      await reachResult(tester, makeResult());
      expect(env.probe.lineProgress, lessThan(0.2));
      expect(env.probe.revealProgress, 0);

      // A12.3 sequence: line 700–1250 ms, answer pin 1250–1550 ms.
      await tester.pump(const Duration(milliseconds: 900));
      expect(env.probe.lineProgress, inExclusiveRange(0, 1));
      expect(env.probe.revealProgress, 0);

      await tester.pump(const Duration(milliseconds: 450));
      expect(env.probe.lineProgress, closeTo(1, 1e-9));
      expect(env.probe.revealProgress, inExclusiveRange(0, 1));

      await finishAnimation(tester);
      expect(env.probe.lineProgress, 1);
      expect(env.probe.revealProgress, 1);
      expect(_scoreText(tester), '7.000');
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
      // Small map (A12.3): only the two words, no distance pill; the
      // distance is next to the "Konum" title.
      expect(o.distanceLabel, isNull);
      expect(o.correctLabel, 'Gerçek');
      expect(o.guessLabel, 'Tahminin');
      expect(_keyText(tester, 'distance-note'), '321 km uzakta');
      expect(env.probe.lastConfig!.tapEnabled, isFalse);

      // Enlarged map: place names and the distance pill.
      await _enlargeMap(tester);
      final big = env.probe.lastConfig!.overlay;
      expect(big.distanceLabel, '≈ 321 km');
      expect(big.correctLabel, 'Gerçek · İstanbul'); // server's place label
      expect(big.guessLabel, 'Tahminin'); // no place found on the map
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
      await _enlargeMap(tester);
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
      await _enlargeMap(tester);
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
      expect(env.probe.lastConfig!.overlay.guessLabel, 'Tahminin');
      await _enlargeMap(tester);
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

  group('layouts: no overflow, no page scroll', () {
    setUpAll(loadGoldenFonts);

    for (final size in const [
      Size(900, 500),
      Size(1024, 768),
      Size(1366, 650),
      Size(1440, 900),
      Size(1536, 730),
      Size(1920, 910),
    ]) {
      testWidgets('${size.width.toInt()}x${size.height.toInt()}: long texts, '
          '3 hints', (tester) async {
        await reachResult(
          tester,
          makeResult(
            yearMin: 1900,
            yearMax: 1930,
            guessYear: 1890,
            author: 'Çok Uzun Bir Fotoğrafçı Adı Soyadı',
            license: 'CC BY-SA 4.0',
            titleTr:
                'Galata Köprüsü ve Eminönü Meydanı, Haliç Manzarası, İstanbul',
            hintPenalty: 1500,
          ),
          size: size,
          round: RoundStartSetup(
            round: makeRound(hints: [hintCard(1), hintCard(2), hintCard(3)]),
          ),
        );
        await finishAnimation(tester);
        expect(tester.takeException(), isNull);
        final next = tester.getRect(buttonLabeled('Sonraki tur'));
        expect(next.bottom, closeTo(size.height - 18, 0.5));
        final map = tester.getRect(find.byKey(const ValueKey('fake-map')));
        expect(map.height, greaterThanOrEqualTo(120));
        expect(map.bottom, lessThanOrEqualTo(next.top));
        // The timeline stays while the map keeps 140 px (1536×730 too);
        // only a lower window drops it.
        final timeline = find.byKey(const ValueKey('result-timeline'));
        if (size.height >= 730) expect(timeline, findsOneWidget);
        if (timeline.evaluate().isNotEmpty) {
          expect(map.height, greaterThanOrEqualTo(140));
        }
        final card = tester.getRect(find.byKey(const ValueKey('answer-card')));
        final photo = tester.getRect(find.byKey(const ValueKey('photo-frame')));
        expect(card.top, greaterThanOrEqualTo(photo.top));
        await tester.tap(find.byKey(const ValueKey('answer-hints-button')));
        await tester.pump();
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the result map leaves room for the pin captions', (
      tester,
    ) async {
      await reachResult(tester, makeResult());
      await finishAnimation(tester);
      final pad = env.probe.lastConfig!.fitPadding!;
      expect(pad.top, greaterThan(40));
      expect(pad.right, greaterThanOrEqualTo(44));
      expect(pad.bottom, greaterThanOrEqualTo(34));
    });
  });
}

/// Optional round / game of the first `start_round`.
class RoundStartSetup {
  const RoundStartSetup({required this.round, this.game});

  final dynamic round;
  final dynamic game;
}
