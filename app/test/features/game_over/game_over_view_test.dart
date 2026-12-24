import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/widgets/avatar_button.dart';
import 'package:histoguessr/app/app_router.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/game_models.dart';
import 'package:histoguessr/core/widgets/place_year_text.dart';
import 'package:histoguessr/core/widgets/rounds_table.dart';
import 'package:histoguessr/core/widgets/score_card.dart';
import 'package:histoguessr/core/widgets/score_square.dart';
import 'package:histoguessr/core/widgets/skeleton_box.dart';

import '../../helpers/fake_auth_gateway.dart';
import '../../helpers/fake_game_api.dart';
import '../../helpers/golden_helpers.dart' show loadGoldenFonts;
import '../guess/guess_test_app.dart';
import 'game_over_test_env.dart';

/// A table cell's "place · years" (A12.3: the years are one unbreakable
/// piece of the line).
Finder _placeYear(String place, String years) => find.byWidgetPredicate(
  (w) => w is PlaceYearText && w.place == place && w.years == years,
);

void main() {
  late GameOverEnv env;

  setUpAll(loadGoldenFonts);
  setUp(() => env = GameOverEnv());

  group('content', () {
    testWidgets('summary card, sentence, total and the rounds table', (
      tester,
    ) async {
      env.gameIsOver();
      await env.open(tester);

      expect(find.text('Oyun bitti'), findsOneWidget);
      expect(
        find.text('En iyi turun: İkinci. En zorlandığın: Üçüncü.'),
        findsOneWidget,
      );
      expect(find.text('/ 50.000'), findsOneWidget);
      // total: summary card + score card
      expect(find.text('27.000'), findsNWidgets(2));
      expect(env.api.calls.where((c) => c == 'getGameSummary'), hasLength(1));
      // the old plain box is gone
      expect(find.text('Toplam puan: 27.000'), findsNothing);

      for (final h in [
        'KARE',
        'DOĞRU CEVAP',
        'TAHMİNİN',
        'YIL',
        'KONUM',
        'TOPLAM',
      ]) {
        expect(find.text(h), findsOneWidget);
      }
      expect(find.text('Turlar'), findsOneWidget);
      expect(_placeYear('Birinci', '1905'), findsOneWidget);
      expect(find.text('Gerçek fotoğraf'), findsNWidgets(5));
      expect(find.text('1900'), findsNWidgets(5)); // every guess is 1900
      expect(find.text('5 yıl · 303 km'), findsNWidgets(5));
      expect(find.text('4.000'), findsWidgets); // thousands separator
    });

    testWidgets('table rows: range, BC, AI, no guess and hint penalty', (
      tester,
    ) async {
      env.api.summary = makeFinishedGame(
        total: 12000,
        rounds: [
          makeFinishedRound(
            number: 1,
            titleTr: 'Birinci',
            yearMin: 1873,
            yearMax: 1877,
          ),
          makeFinishedRound(
            number: 2,
            titleTr: 'Parthenon',
            yearMin: -499,
            yearMax: -499,
            guessYear: -450,
            yearError: 49,
            distanceKm: 12.4,
            kind: 'ai',
          ),
          makeFinishedRound(number: 3, titleTr: 'Süresiz', guessYear: null),
          makeFinishedRound(number: 4, hintPenalty: 1500),
          makeFinishedRound(number: 5, yearError: 1),
        ],
      );
      env.gameIsOver(total: 12000);
      await env.open(tester);

      expect(_placeYear('Birinci', '1873–1877'), findsOneWidget);
      expect(_placeYear('Parthenon', 'MÖ\u00A0500'), findsOneWidget);
      expect(find.text('MÖ\u00A0451'), findsOneWidget); // guess -450 -> 451 BC
      expect(find.text('49 yıl · 12 km'), findsOneWidget);
      expect(find.text('AI canlandırma'), findsOneWidget);
      expect(_placeYear('Süresiz', '1905'), findsOneWidget);
      expect(find.text('Tahmin yok'), findsOneWidget);
      expect(find.text('1 yıl · 303 km'), findsOneWidget);
      expect(find.text('−1.500'), findsOneWidget);
    });

    testWidgets('a title ending with its year: table and sentence once', (
      tester,
    ) async {
      env.api.summary = makeFinishedGame(
        rounds: [
          for (var i = 1; i <= 5; i++)
            makeFinishedRound(
              number: i,
              titleTr: 'Açık tramvay $i, 1962',
              yearMin: 1962,
              yearMax: 1962,
            ),
        ],
      );
      env.gameIsOver();
      await env.open(tester);
      expect(find.text('En iyi turun: Açık tramvay 1.'), findsOneWidget);
      expect(_placeYear('Açık tramvay 1', '1962'), findsOneWidget);
      expect(find.textContaining(', 1962', findRichText: true), findsNothing);
    });

    testWidgets('all rounds equal: only the best part of the sentence', (
      tester,
    ) async {
      env.api.summary = makeFinishedGame(
        rounds: [
          for (var i = 1; i <= 5; i++)
            makeFinishedRound(number: i, titleTr: 'Aynı $i'),
        ],
      );
      env.gameIsOver();
      await env.open(tester);
      expect(find.text('En iyi turun: Aynı 1.'), findsOneWidget);
    });

    testWidgets('score card: 10 squares with the part scores, no answer', (
      tester,
    ) async {
      env.gameIsOver();
      await env.open(tester);
      final squares = tester
          .widgetList<ScoreSquare>(find.byType(ScoreSquare))
          .map((s) => s.score)
          .toList();
      expect(squares, [
        4000, 5000, 100, 4000, 4000, // year
        3000, 4900, 200, 3000, 3000, // location
      ]);
      expect(find.text('Skor kartın'), findsOneWidget);
      expect(find.text('/ 50.000 · Serbest oyun'), findsOneWidget);
      expect(find.text('histoguessr.test · Sen de dene'), findsOneWidget);
      final card = find.byType(ScoreCard);
      expect(
        find.descendant(of: card, matching: find.textContaining('Galata')),
        findsNothing,
      );
      expect(
        find.descendant(of: card, matching: find.textContaining('Birinci')),
        findsNothing,
      );
      expect(
        find.text(
          'Kart cevapları göstermez; arkadaşların aynı kareleri bozulmadan '
          'oynayabilir.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('daily game: header subtitle and share heading', (
      tester,
    ) async {
      env.api.meta = const GameMeta(
        isDaily: true,
        dailyDate: '2026-11-17',
        regionId: null,
      );
      env.api.summary = makeFinishedGame(daily: true);
      env.gameIsOver();
      await env.open(tester);
      expect(find.text('Günlük meydan okuma · 17 Kasım'), findsOneWidget);
      expect(find.text('/ 50.000 · Günlük meydan okuma'), findsOneWidget);

      await tester.tap(find.text('Metni kopyala'));
      await env.settle(tester);
      expect(
        env.share.copied.single.split('\n').first,
        'PastPin · Günlük · 17 Kasım',
      );
    });

    testWidgets('English texts', (tester) async {
      env = GameOverEnv(locale: const Locale('en'));
      env.gameIsOver();
      await env.open(tester);
      expect(find.text('Game over'), findsOneWidget);
      expect(
        find.text('Your best round: Second. Your toughest: Third.'),
        findsOneWidget,
      );
      expect(find.text('Rounds'), findsOneWidget);
      expect(find.text('Your score card'), findsOneWidget);
      expect(find.text('Play free play'), findsOneWidget);
      expect(find.text('5 years · 303 km'), findsNWidgets(5));
      expect(find.text('27,000'), findsNWidgets(2));
    });
  });

  group('sharing', () {
    testWidgets('copy text: the share text goes to the clipboard + toast', (
      tester,
    ) async {
      env.gameIsOver();
      await env.open(tester);
      await tester.tap(find.text('Metni kopyala'));
      await env.settle(tester);
      expect(
        env.share.copied.single,
        'PastPin · Serbest oyun\n'
        '27.000 / 50.000\n'
        'Yıl 🟨🟨⬛🟨🟨\n'
        'Konum 🟦🟨⬛🟦🟦\n'
        'histoguessr.test',
      );
      expect(find.text('Metin kopyalandı'), findsOneWidget);
    });

    testWidgets('a clipboard failure shows an error toast', (tester) async {
      env.share.copyFails = true;
      env.gameIsOver();
      await env.open(tester);
      await tester.tap(find.text('Metni kopyala'));
      await env.settle(tester);
      expect(find.text('Metin kopyalanamadı'), findsOneWidget);
    });

    testWidgets('WhatsApp and X open the share text in a new tab', (
      tester,
    ) async {
      env.gameIsOver();
      await env.open(tester);
      await tester.tap(find.text('WhatsApp'));
      await env.settle(tester);
      await tester.tap(find.text('X'));
      await env.settle(tester);
      final wa = env.share.opened[0];
      final x = env.share.opened[1];
      expect(wa.host, 'wa.me');
      expect(x.host, 'x.com');
      expect(x.path, '/intent/post');
      for (final u in [wa, x]) {
        final text = u.queryParameters['text']!;
        expect(text, startsWith('PastPin · Serbest oyun\n27.000 / 50.000'));
        expect(text, endsWith('histoguessr.test'));
        expect(text, isNot(contains('Birinci')));
      }
    });

    testWidgets('download: the card becomes a PNG named by the date', (
      tester,
    ) async {
      env.gameIsOver();
      await env.open(tester);
      await tester.runAsync(() async {
        await tester.tap(find.text('Görseli indir'));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pump();
      expect(env.share.saved, hasLength(1));
      expect(env.share.saved.single.name, 'pastpin-2026-11-17.png');
      final bytes = env.share.saved.single.bytes;
      // PNG signature
      expect(bytes.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
    });

    testWidgets('semantics: the score card is one labelled node', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      env.gameIsOver();
      await env.open(tester);
      expect(
        find.bySemanticsLabel(
          'Paylaşılabilir skor kartı: 17 Kasım 2026, 27.000 puan',
        ),
        findsOneWidget,
      );
      // one summary sentence per table row
      expect(
        find.bySemanticsLabel(RegExp(r'^Tur 1: Birinci, 1905\.')),
        findsOneWidget,
      );
      handle.dispose();
    });
  });

  group('loading and errors', () {
    testWidgets('a skeleton shows while the summary loads', (tester) async {
      env.api.summaryGate = Completer();
      env.gameIsOver();
      await env.open(tester);
      expect(find.byType(SkeletonBox), findsWidgets);
      expect(find.text('Oyun bitti'), findsNothing);

      env.api.summaryGate!.complete();
      await env.settle(tester);
      expect(find.text('Oyun bitti'), findsOneWidget);
    });

    testWidgets('an error shows the message and "Tekrar dene" reloads', (
      tester,
    ) async {
      env.api.summary = const NetworkError();
      env.gameIsOver();
      await env.open(tester);
      expect(find.text('Oyun bitti'), findsNothing);
      expect(find.textContaining('Bağlantı kurulamadı'), findsWidgets);
      expect(buttonLabeled('Tekrar dene'), findsOneWidget);

      env.api.summary = makeFinishedGame();
      await tester.tap(find.text('Tekrar dene'));
      await env.settle(tester);
      expect(find.text('Oyun bitti'), findsOneWidget);
      expect(env.api.summaryCalls, 2);
    });

    testWidgets('game_not_finished goes back to the rounds (load again)', (
      tester,
    ) async {
      env.api.summary = const GameNotFinished();
      env.gameIsOver();
      env.api.startRounds.add(makeStart(makeRound(number: 3)));
      await env.open(tester);
      await env.settle(tester);
      await env.settle(tester);
      expect(env.api.calls.where((c) => c == 'startRound'), hasLength(2));
      expect(find.text('Oyun bitti'), findsNothing);
      expect(find.text('Ne zaman?'), findsOneWidget);
    });
  });

  group('Sign-in links (A7.1a)', () {
    testWidgets('a guest sees the save-score link and it opens the login', (
      tester,
    ) async {
      env.gameIsOver();
      await env.open(tester);
      expect(find.text('Giriş yap'), findsOneWidget);
      expect(find.text('Skorunu kaydetmek için giriş yap'), findsOneWidget);
      await tester.tap(find.text('Skorunu kaydetmek için giriş yap'));
      await env.settle(tester);
      final uri = env.router.routerDelegate.currentConfiguration.uri;
      expect(uri.path, '/giris');
      expect(uri.queryParameters['donus'], '/oyun/g1');
    });

    testWidgets('a permanent account sees neither', (tester) async {
      env = GameOverEnv(
        authGateway: FakeAuthGateway(anonymous: false, email: 'a@b.co'),
      );
      env.gameIsOver();
      await env.open(tester);
      expect(find.text('Giriş yap'), findsNothing);
      expect(find.text('Skorunu kaydetmek için giriş yap'), findsNothing);
      // A11.0a: the header shows the chosen avatar.
      expect(
        tester.widget<AvatarButton>(find.byType(AvatarButton)).avatarId,
        3,
      );
    });

    testWidgets('no sign-in button while the game is being played', (
      tester,
    ) async {
      env.api.startRounds.add(makeStart(makeRound()));
      await env.open(tester);
      expect(find.text('Giriş yap'), findsNothing);
    });
  });

  group('Back to the Daily page (A6.2)', () {
    testWidgets('a daily game shows the link and it opens /gunluk', (
      tester,
    ) async {
      env.api.summary = makeFinishedGame(daily: true, dailyDate: '2026-11-18');
      env.api.dailyStatuses.add(makeDailyStatus());
      env.gameIsOver();
      await env.open(tester);
      expect(find.text('Günlük sayfasına dön'), findsOneWidget);
      await tester.tap(find.text('Günlük sayfasına dön'));
      await env.settle(tester);
      expect(
        env.router.routerDelegate.currentConfiguration.uri.path,
        AppRoutes.daily,
      );
    });

    testWidgets('a free game has no such link', (tester) async {
      env.gameIsOver();
      await env.open(tester);
      expect(find.text('Günlük sayfasına dön'), findsNothing);
      expect(find.text('Serbest oyna'), findsOneWidget);
    });
  });

  group('Play free play', () {
    testWidgets('opens the setup screen and creates no game (A6.1)', (
      tester,
    ) async {
      env.gameIsOver();
      await env.open(tester);
      await tester.tap(find.text('Serbest oyna'));
      await env.settle(tester);
      expect(env.api.calls, isNot(contains('createFreeGame')));
      expect(
        env.router.routerDelegate.currentConfiguration.uri.path,
        AppRoutes.play,
      );
      expect(find.text('Serbest Oyun'), findsOneWidget);
    });
  });

  group('layout', () {
    for (final width in [360.0, 400.0, 800.0]) {
      testWidgets('${width.toInt()} px: one column, no overflow', (
        tester,
      ) async {
        env.gameIsOver();
        await env.open(tester, size: Size(width, 2600));
        expect(tester.takeException(), isNull);
        // the score card sits below the rounds table
        final table = tester.getTopLeft(find.byType(RoundsTable));
        final card = tester.getTopLeft(find.byType(ScoreCard));
        expect(card.dy, greaterThan(table.dy));
        expect(card.dx, lessThanOrEqualTo(table.dx + 1));
        // the table scrolls sideways instead of shrinking
        final scroll = find.descendant(
          of: find.byType(RoundsTable),
          matching: find.byType(SingleChildScrollView),
        );
        expect(scroll, findsOneWidget);
        expect(
          tester.getSize(find.byType(SingleChildScrollView).last).width,
          lessThanOrEqualTo(width),
        );
      });
    }

    testWidgets('wide: two columns, score card on the right (380 px)', (
      tester,
    ) async {
      env.gameIsOver();
      await env.open(tester);
      expect(tester.takeException(), isNull);
      final table = tester.getRect(find.byType(RoundsTable));
      final card = tester.getRect(find.byType(ScoreCard));
      expect(card.left, greaterThan(table.right));
      expect(card.width, closeTo(380, 1));
      expect(card.width, closeTo(card.height, 1)); // square
    });
  });
}
