import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/app/app_router.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/game_models.dart';
import 'package:histoguessr/core/widgets/daily_slot_row.dart';
import 'package:histoguessr/core/widgets/score_square.dart';
import 'package:histoguessr/core/widgets/skeleton_box.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../helpers/fake_game_api.dart';
import '../../helpers/golden_helpers.dart' show loadGoldenFonts;
import '../guess/guess_test_app.dart';
import '../play_setup/play_setup_test_env.dart';

const _fiveRounds = [
  (4200, 4100),
  (4800, 4950),
  (1500, 2600),
  (0, 0),
  (5000, 3900),
];

Finder get _countdown => find.byKey(const ValueKey('daily-countdown'));

void main() {
  setUpAll(loadGoldenFonts);

  late PlayEnv env;
  setUp(() => env = PlayEnv(initialLocation: AppRoutes.daily));

  Future<void> openWith(
    WidgetTester tester,
    DailyStatus status, {
    Size size = const Size(1440, 900),
  }) async {
    env.api.dailyStatuses.add(status);
    await env.open(tester, size: size);
  }

  DailyStatus completed() =>
      makeDailyStatus(state: DailyState.completed, rounds: _fiveRounds);
  DailyStatus inProgress() => makeDailyStatus(
    state: DailyState.inProgress,
    rounds: _fiveRounds.take(2).toList(),
  );

  group('not started', () {
    testWidgets('heading, five numbered slots, three info tiles, Başla', (
      tester,
    ) async {
      await openWith(tester, makeDailyStatus());
      expect(find.text('18 Kasım 2026 · Çarşamba'), findsOneWidget);
      expect(find.text('Günlük Meydan Okuma'), findsOneWidget);
      expect(
        find.text('Herkese aynı 5 kare. Günde bir kez oynanır.'),
        findsOneWidget,
      );
      for (var n = 1; n <= 5; n++) {
        expect(find.text('$n'), findsOneWidget);
      }
      for (final t in [
        '5 tur',
        'En fazla 50.000 puan',
        'Tur başına 2 dakika',
        'Süre bitince tahminin gönderilir',
        'İpucu yok',
        'Herkes eşit şartlarda oynar',
        'Başla',
      ]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      expect(find.byIcon(LucideIcons.check), findsNothing);
      expect(find.textContaining('tur tamamlandı'), findsNothing);
    });

    testWidgets(
      'no photo: no Image widget, no image URL, only the status call',
      (tester) async {
        await openWith(tester, makeDailyStatus());
        expect(find.byType(Image), findsNothing);
        expect(find.byType(RawImage), findsNothing);
        expect(find.byType(DailySlotRow), findsOneWidget);
        expect(env.api.calls, ['getDailyStatus']);
      },
    );

    testWidgets('English date and texts', (tester) async {
      env = PlayEnv(
        locale: const Locale('en'),
        initialLocation: AppRoutes.daily,
      );
      await openWith(tester, makeDailyStatus());
      expect(find.text('Wednesday · 18 November 2026'), findsOneWidget);
      expect(find.text('Daily Challenge'), findsOneWidget);
      expect(find.text('Start'), findsOneWidget);
    });

    testWidgets('Başla starts the game and opens it', (tester) async {
      env.api.dailyGames.add(dailyGame('d1'));
      env.api.startRounds.add(makeStart(makeRound()));
      await openWith(tester, makeDailyStatus());
      await tester.tap(find.text('Başla'));
      await env.settle(tester);
      expect(env.api.calls, contains('startDailyGame'));
      expect(env.path, '/oyun/d1');
      expect(find.text('Ne zaman?'), findsOneWidget);
    });

    testWidgets('a second tap while starting does nothing', (tester) async {
      env.api.dailyGames.add(dailyGame('d1'));
      env.api.startRounds.add(makeStart(makeRound()));
      await openWith(tester, makeDailyStatus());
      await tester.tap(find.text('Başla'));
      await tester.tap(find.text('Başla'), warnIfMissed: false);
      await env.settle(tester);
      expect(env.api.calls.where((c) => c == 'startDailyGame'), hasLength(1));
    });

    testWidgets('a start error is shown and the button works again', (
      tester,
    ) async {
      env.api.dailyGames.add(const NotEnoughImages());
      await openWith(tester, makeDailyStatus());
      await tester.tap(find.text('Başla'));
      await env.settle(tester);
      expect(env.path, AppRoutes.daily);
      expect(
        find.text('Bu filtreyle yeterli görsel yok. Filtreleri genişletin.'),
        findsOneWidget,
      );
      expect(isEnabled(tester, 'Başla'), isTrue);
    });
  });

  group('in progress', () {
    testWidgets('progress line, checks on played slots, Devam et', (
      tester,
    ) async {
      await openWith(tester, inProgress());
      expect(find.text('2 / 5 tur tamamlandı'), findsOneWidget);
      expect(find.byIcon(LucideIcons.check), findsNWidgets(2));
      expect(find.text('Devam et'), findsOneWidget);
      expect(find.text('Başla'), findsNothing);
      expect(find.byType(Image), findsNothing);
      expect(env.api.calls, ['getDailyStatus']);
    });

    testWidgets('Devam et opens the existing game', (tester) async {
      env.api.dailyGames.add(dailyGame('d7'));
      env.api.startRounds.add(makeStart(makeRound()));
      await openWith(tester, inProgress());
      await tester.tap(find.text('Devam et'));
      await env.settle(tester);
      expect(env.path, '/oyun/d7');
    });
  });

  group('completed', () {
    testWidgets('total, squares, buttons and the countdown strip', (
      tester,
    ) async {
      await openWith(tester, completed());
      expect(find.text('Bugünkü skorun'), findsOneWidget);
      expect(find.text('31.050'), findsOneWidget);
      expect(find.text('/ 50.000 puan'), findsOneWidget);
      expect(find.byType(ScoreSquare), findsNWidgets(10));
      expect(find.text('Yıl'), findsOneWidget);
      expect(find.text('Konum'), findsOneWidget);
      expect(find.text('Sonucu paylaş'), findsOneWidget);
      expect(find.text('Cevapları gör'), findsOneWidget);
      expect(find.text('Yeni oyuna kalan süre'), findsOneWidget);
      expect(find.text('Beklerken serbest oyna'), findsOneWidget);
      expect(find.byType(DailySlotRow), findsNothing);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets(
      'Sonucu paylaş copies the text: date, total, squares, no answer',
      (tester) async {
        await openWith(tester, completed());
        await tester.tap(find.text('Sonucu paylaş'));
        await env.settle(tester);
        expect(env.share.copied, hasLength(1));
        final text = env.share.copied.single;
        expect(
          text,
          startsWith('HistoGuessr · Günlük · 18 Kasım\n31.050 / 50.000'),
        );
        expect(text, contains('Yıl 🟧🟧🟫⬛🟧'));
        expect(text, contains('Konum 🟧🟧🟨⬛🟨'));
        expect(text, endsWith('histoguessr.test'));
        expect(find.text('Metin kopyalandı'), findsOneWidget);
      },
    );

    testWidgets('Cevapları gör opens the game (game-over view)', (
      tester,
    ) async {
      env.api.dailyGames.add(dailyGame('d1'));
      env.api.startRounds.add(
        makeStart(
          null,
          game: makeGame(status: 'completed', total: 31050, played: 5),
        ),
      );
      env.api.summary = makeFinishedGame(total: 31050, daily: true);
      await openWith(tester, completed());
      await tester.tap(find.text('Cevapları gör'));
      await env.settle(tester);
      expect(env.path, '/oyun/d1');
    });

    testWidgets('Beklerken serbest oyna goes to /oyna', (tester) async {
      await openWith(tester, completed());
      await tester.tap(find.text('Beklerken serbest oyna'));
      await env.settle(tester);
      expect(env.path, AppRoutes.play);
    });
  });

  group('countdown', () {
    // Server clock runs 3 minutes ahead of the (fake) client clock.
    DailyStatus skewed({DateTime? next}) {
      final serverNow = t0.add(const Duration(minutes: 3));
      return makeDailyStatus(
        state: DailyState.completed,
        rounds: _fiveRounds,
        serverNow: serverNow,
        next: next ?? serverNow.add(const Duration(hours: 1)),
      );
    }

    testWidgets('uses next_daily_starts_at − (client clock + server offset)', (
      tester,
    ) async {
      await openWith(tester, skewed());
      expect(tester.widget<Text>(_countdown).data, '01:00:00');
      env.clock.advance(const Duration(seconds: 61));
      env.ticker.tick();
      await tester.pump();
      expect(tester.widget<Text>(_countdown).data, '00:58:59');
    });

    testWidgets('at zero the status is read again, once', (tester) async {
      final serverNow = t0.add(const Duration(minutes: 3));
      env.api.dailyStatuses.addAll([
        skewed(next: serverNow.add(const Duration(seconds: 30))),
        makeDailyStatus(date: '2026-11-19'),
      ]);
      await env.open(tester);
      expect(env.api.dailyStatusCalls, 1);
      expect(tester.widget<Text>(_countdown).data, '00:00:30');

      env.clock.advance(const Duration(seconds: 31));
      env.ticker.tick();
      await env.settle(tester);
      expect(env.api.dailyStatusCalls, 2);
      // The new day: not started, new date, no countdown strip.
      expect(find.text('19 Kasım 2026 · Perşembe'), findsOneWidget);
      expect(find.text('Başla'), findsOneWidget);

      env.ticker.tick();
      env.ticker.tick();
      await env.settle(tester);
      expect(env.api.dailyStatusCalls, 2);
    });
  });

  group('loading and errors', () {
    testWidgets('skeleton while loading', (tester) async {
      env.api.dailyStatusGate = Completer();
      env.api.dailyStatuses.add(makeDailyStatus());
      await tester.pumpWidget(env.app());
      await tester.pump();
      expect(find.byType(SkeletonBox), findsWidgets);
      expect(find.text('Başla'), findsNothing);
      env.api.dailyStatusGate!.complete();
      await env.settle(tester);
      expect(find.text('Başla'), findsOneWidget);
    });

    testWidgets('a failed load shows the message and Tekrar dene works', (
      tester,
    ) async {
      env.api.dailyStatuses.addAll([const NetworkError(), makeDailyStatus()]);
      await env.open(tester);
      expect(find.textContaining('Bağlantı kurulamadı'), findsOneWidget);
      expect(find.text('Başla'), findsNothing);
      await tester.tap(find.text('Tekrar dene'));
      await env.settle(tester);
      expect(find.text('Başla'), findsOneWidget);
    });
  });

  group('navigation', () {
    testWidgets('the header: Günlük is active, Oyna opens /oyna', (
      tester,
    ) async {
      await openWith(tester, makeDailyStatus());
      await tester.tap(find.text('Oyna'));
      await env.settle(tester);
      expect(env.path, AppRoutes.play);
    });

    testWidgets('the logo stays on /gunluk', (tester) async {
      await openWith(tester, makeDailyStatus());
      await tester.tap(find.bySemanticsLabel('HistoGuessr'));
      await env.settle(tester);
      expect(env.path, AppRoutes.daily);
    });
  });

  group('layout', () {
    final states = <String, DailyStatus Function()>{
      'not started': () => makeDailyStatus(),
      'in progress': inProgress,
      'completed': completed,
    };
    for (final width in [360.0, 400.0, 800.0]) {
      for (final e in states.entries) {
        testWidgets('${width.toInt()} px ${e.key}: no overflow', (
          tester,
        ) async {
          await openWith(tester, e.value(), size: Size(width, 2200));
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('narrow: slots wrap 3 + 2 and tiles stack', (tester) async {
      await openWith(tester, makeDailyStatus(), size: const Size(360, 2200));
      final one = tester.getRect(find.text('1'));
      final four = tester.getRect(find.text('4'));
      expect(four.top, greaterThan(one.bottom));
      final t1 = tester.getRect(find.text('5 tur'));
      final t2 = tester.getRect(find.text('Tur başına 2 dakika'));
      expect(t2.top, greaterThan(t1.bottom));
    });

    for (final e in {
      'not started': () => makeDailyStatus(),
      'completed': completed,
    }.entries) {
      testWidgets('1440x900 ${e.key}: no scrolling', (tester) async {
        await openWith(tester, e.value());
        final scroll = tester.state<ScrollableState>(
          find.byType(Scrollable).first,
        );
        expect(scroll.position.maxScrollExtent, 0);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('content is at most 880 wide and centered', (tester) async {
      await openWith(tester, makeDailyStatus());
      final title = tester.getRect(find.text('Günlük Meydan Okuma'));
      expect((title.left + title.right) / 2, closeTo(720, 1));
      final slots = tester.getRect(find.byType(DailySlotRow));
      expect(slots.width, lessThanOrEqualTo(880));
    });
  });
}
