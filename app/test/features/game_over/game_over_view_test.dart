import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/widgets/avatar_button.dart';
import 'package:histoguessr/app/app_router.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/game_models.dart';
import 'package:histoguessr/core/widgets/place_year_text.dart';
import 'package:histoguessr/core/widgets/round_photo_cards.dart';
import 'package:histoguessr/core/widgets/score_card.dart';
import 'package:histoguessr/core/widgets/flap_number.dart';
import 'package:histoguessr/core/widgets/skeleton_box.dart';
import 'package:histoguessr/features/play_setup/play_setup_state.dart';

import '../../helpers/fake_auth_gateway.dart';
import '../../helpers/fake_game_api.dart';
import '../../helpers/golden_helpers.dart' show loadGoldenFonts;
import '../../helpers/tap_target_audit.dart';
import '../guess/guess_test_app.dart';
import 'game_over_test_env.dart';

/// A card's "place · years" (A12.3: the years are one unbreakable
/// piece of the line).
Finder _placeYear(String place, String years) => find.byWidgetPredicate(
  (w) => w is PlaceYearText && w.place == place && w.years == years,
);

String _total(WidgetTester tester) => tester
    .widget<FlapBoard>(find.byKey(const ValueKey('game-over-total')))
    .text;

String _sentence(WidgetTester tester) => tester
    .widget<Text>(find.byKey(const ValueKey('game-over-sentence')))
    .textSpan!
    .toPlainText();

Finder get _dialog => find.byKey(const ValueKey('score-card-dialog'));

void main() {
  late GameOverEnv env;

  setUpAll(loadGoldenFonts);
  setUp(() => env = GameOverEnv());

  group('content', () {
    testWidgets('total, sentence and one card per round', (tester) async {
      env.gameIsOver();
      await env.open(tester);

      expect(find.text('Oyun bitti'), findsOneWidget);
      expect(_total(tester), '27.000');
      expect(
        _sentence(tester),
        '50.000 üzerinden · En iyi karen İkinci, en zoru Üçüncü',
      );
      expect(env.api.calls.where((c) => c == 'getGameSummary'), hasLength(1));
      expect(_placeYear('Birinci', '1905'), findsOneWidget);
      expect(find.text('Sen 1900 dedin · 5 yıl'), findsNWidgets(5));
      expect(find.text('303 km uzakta'), findsNWidgets(5));
      expect(find.text('9.900'), findsOneWidget); // score on the photo
      expect(find.text('4.000'), findsWidgets); // thousands separator
      // Real photos carry no tag.
      expect(find.text('AI canlandırma'), findsNothing);
    });

    testWidgets('cards: range, BC, AI, no guess and hint penalty', (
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
      // guess -450 -> 451 BC
      expect(find.text('Sen MÖ\u00A0451 dedin · 49 yıl'), findsOneWidget);
      expect(find.text('12 km uzakta'), findsOneWidget);
      expect(find.text('AI canlandırma'), findsOneWidget);
      expect(_placeYear('Süresiz', '1905'), findsOneWidget);
      expect(find.text('Tahmin yok'), findsOneWidget);
      expect(find.text('Sen 1900 dedin · 1 yıl'), findsOneWidget);
      expect(find.text('İpucu −1.500'), findsOneWidget);
    });

    testWidgets('a title ending with its year: card and sentence once', (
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
      expect(_sentence(tester), endsWith('En iyi karen Açık tramvay 1'));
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
      expect(_sentence(tester), '50.000 üzerinden · En iyi karen Aynı 1');
    });

    testWidgets('a title that names the year anywhere: written once', (
      tester,
    ) async {
      const title = "1889 Paris Dünya Fuarı'nda Eyfel Kulesi";
      env.api.summary = makeFinishedGame(
        rounds: [
          for (var i = 1; i <= 5; i++)
            makeFinishedRound(
              number: i,
              titleTr: i == 5 ? '18890 kişilik fuar' : title,
              yearMin: 1889,
              yearMax: 1889,
              yearError: 0,
            ),
        ],
      );
      env.gameIsOver();
      await env.open(tester);
      expect(find.text(title), findsNWidgets(4));
      expect(find.text('1889'), findsOneWidget); // round 5
    });

    testWidgets('a title that ends with the year keeps it, once', (
      tester,
    ) async {
      env.api.summary = makeFinishedGame(
        rounds: [
          for (var i = 1; i <= 5; i++)
            makeFinishedRound(
              number: i,
              titleTr: 'Bastille Günü, 14 Temmuz 1944',
              yearMin: 1944,
              yearMax: 1944,
              yearError: 0,
            ),
        ],
      );
      env.gameIsOver();
      await env.open(tester);
      expect(find.text('Bastille Günü, 14 Temmuz 1944'), findsNWidgets(5));
      expect(find.textContaining('1944 · 1944'), findsNothing);
      expect(find.text('Sen 1900 dedin · tam isabet'), findsNWidgets(5));
    });

    testWidgets('ten score squares; the image preview holds no answer', (
      tester,
    ) async {
      env.gameIsOver();
      await env.open(tester);
      expect(find.byKey(const ValueKey('score-square')), findsNWidgets(10));
      expect(find.byType(ScoreCard), findsNothing);
      await tester.tap(find.text('İndir'));
      await env.settle(tester);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Skor kartın'), findsOneWidget);
      expect(find.text('/ 50.000 · Serbest oyun'), findsOneWidget);
      expect(find.text('histoguessr.test · Sen de dene'), findsOneWidget);
      final card = find.byType(ScoreCard);
      for (final secret in ['Galata', 'Birinci', '1905']) {
        expect(
          find.descendant(of: card, matching: find.textContaining(secret)),
          findsNothing,
        );
      }
      expect(
        find.text(
          'Kart cevapları göstermez; arkadaşların aynı kareleri bozulmadan '
          'oynayabilir.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Kapat'));
      await tester.pumpAndSettle();
      expect(_dialog, findsNothing);
    });

    testWidgets('daily game: share heading', (tester) async {
      env.api.meta = const GameMeta(
        isDaily: true,
        dailyDate: '2026-11-17',
        regionId: null,
      );
      env.api.summary = makeFinishedGame(daily: true);
      env.gameIsOver();
      await env.open(tester);
      await tester.tap(find.text('Kopyala'));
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
        _sentence(tester),
        'Out of 50,000 · Best frame Second, hardest Third',
      );
      expect(find.text('Play again'), findsOneWidget);
      expect(find.text('Save your score'), findsOneWidget);
      expect(find.text('You said 1900 · 5 years'), findsNWidgets(5));
      expect(_total(tester), '27,000');
    });
  });

  group('sharing', () {
    testWidgets('copy text: the share text goes to the clipboard + toast', (
      tester,
    ) async {
      env.gameIsOver();
      await env.open(tester);
      await tester.tap(find.text('Kopyala'));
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
      await tester.tap(find.text('Kopyala'));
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
      await tester.tap(find.text('İndir'));
      await tester.pumpAndSettle();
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
      // one summary sentence per round
      expect(
        find.bySemanticsLabel(RegExp(r'^Tur 1: Birinci, İstanbul, 1905\.')),
        findsOneWidget,
      );
      await tester.tap(find.text('İndir'));
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel(
          'Paylaşılabilir skor kartı: 17 Kasım 2026, 27.000 puan',
        ),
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
      expect(find.text('Ne zaman?'), findsWidgets);
    });
  });

  group('Sign-in links (A7.1a)', () {
    testWidgets('a guest sees the save-score link and it opens the login', (
      tester,
    ) async {
      env.gameIsOver();
      await env.open(tester);
      expect(find.text('Giriş yap'), findsOneWidget);
      expect(find.text('Skorunu kaydet'), findsOneWidget);
      await tester.tap(find.text('Skorunu kaydet'));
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
      expect(find.text('Skorunu kaydet'), findsNothing);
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
      expect(find.text('Yeniden oyna'), findsOneWidget);
    });
  });

  group('Yeniden oyna (A12.4b)', () {
    testWidgets('starts a new game with the remembered setup at once', (
      tester,
    ) async {
      env.setups.stored = const PlaySetup(
        eraIds: ['medieval'],
        regionId: 'europe',
        kind: PlayKind.real,
        time: PlayTime.oneMinute,
      );
      env.api.createdGames.add(createdGame('g2'));
      env.api.createGate = Completer();
      env.gameIsOver();
      await env.open(tester);
      await tester.tap(find.text('Yeniden oyna'));
      await env.settle(tester);
      // Busy: a second tap starts nothing.
      await tester.tap(find.text('Yeniden oyna'), warnIfMissed: false);
      await env.settle(tester);
      expect(env.api.calls.where((c) => c == 'createFreeGame'), hasLength(1));
      final f = env.api.createdFilters.single;
      expect(f.eraIds, ['medieval']);
      expect(f.regionId, 'europe');
      expect(f.kind, 'real');
      expect(env.api.createdTimeLimits.single, 60);
      env.api.createGate!.complete();
      env.api.startRounds.add(makeStart(makeRound()));
      await env.settle(tester);
      expect(
        env.router.routerDelegate.currentConfiguration.uri.path,
        AppRoutes.game('g2'),
      );
    });

    testWidgets('nothing remembered: the defaults', (tester) async {
      env.api.createdGames.add(createdGame('g2'));
      env.gameIsOver();
      await env.open(tester);
      await tester.tap(find.text('Yeniden oyna'));
      await env.settle(tester);
      final f = env.api.createdFilters.single;
      expect((f.eraIds, f.regionId, f.kind), (null, null, null));
      expect(env.api.createdTimeLimits.single, isNull);
    });

    for (final error in const [NotEnoughImages(), NetworkError()]) {
      testWidgets('${error.runtimeType}: the setup page opens', (tester) async {
        env.api.createdGames.add(error);
        env.gameIsOver();
        await env.open(tester);
        await tester.tap(find.text('Yeniden oyna'));
        await env.settle(tester);
        expect(
          env.router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.play,
        );
      });
    }

    testWidgets('leaving while the game is created: no error', (tester) async {
      env.api.createdGames.add(createdGame('g2'));
      env.api.createGate = Completer();
      env.gameIsOver();
      await env.open(tester);
      await tester.tap(find.text('Yeniden oyna'));
      await env.settle(tester);
      env.router.go(AppRoutes.play);
      await env.settle(tester);
      env.api.createGate!.complete();
      await env.settle(tester);
      expect(tester.takeException(), isNull);
      expect(
        env.router.routerDelegate.currentConfiguration.uri.path,
        AppRoutes.play,
      );
    });
  });

  testWidgets('the logo opens the static home page', (tester) async {
    env.gameIsOver();
    await env.open(tester);
    await tester.tap(find.text('PastPin'));
    expect(env.homeOpened, 1);
  });

  group('layout', () {
    double room(WidgetTester tester) => tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .maxScrollExtent;

    for (final size in const [
      Size(360, 740),
      Size(390, 664),
      Size(390, 844),
      Size(768, 1024),
      Size(844, 390),
      Size(1024, 768),
      Size(1440, 900),
      Size(1536, 730),
      Size(1920, 910),
    ]) {
      testWidgets('${size.width.toInt()}x${size.height.toInt()}: no overflow, '
          'touch targets', (tester) async {
        final handle = tester.ensureSemantics();
        env.gameIsOver();
        await env.open(tester, size: size);
        expect(tester.takeException(), isNull);
        expect(smallTapTargets(tester), isEmpty);
        if (size.width >= 1440) expect(room(tester), 0);
        handle.dispose();
      });
    }

    testWidgets('wide: the cards fill the row, photos and bars line up', (
      tester,
    ) async {
      env.api.summary = makeFinishedGame(
        rounds: [
          for (var i = 1; i <= 5; i++)
            makeFinishedRound(
              number: i,
              titleTr: i == 3
                  ? 'Uzun bir başlık, iki satıra iner mutlaka'
                  : 'A',
            ),
        ],
      );
      env.gameIsOver();
      await env.open(tester, size: const Size(1536, 730));
      final cards = tester.getRect(find.byType(RoundPhotoCards));
      expect(cards.left, 48);
      expect(cards.right, 1536 - 48);
      final bars = {
        for (final e in find.text('303 km uzakta').evaluate())
          tester.getTopLeft(find.byElementPredicate((x) => x == e)).dx,
      };
      expect(bars, hasLength(5));
      final years = {
        for (final e
            in find
                .descendant(
                  of: find.byType(RoundPhotoCards),
                  matching: find.text('Yıl'),
                )
                .evaluate())
          tester.getTopLeft(find.byElementPredicate((x) => x == e)).dy,
      };
      expect(years, hasLength(1), reason: 'one line of bars');
    });
  });
}
