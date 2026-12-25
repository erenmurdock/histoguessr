import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/app/app_router.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/game_models.dart';
import 'package:histoguessr/core/theme/app_page_theme.dart';
import 'package:histoguessr/core/widgets/app_button.dart';
import 'package:histoguessr/core/widgets/daily_frame.dart';
import 'package:histoguessr/core/widgets/flap_number.dart';
import 'package:histoguessr/core/widgets/inline_score_bar.dart';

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

String _countdown(WidgetTester tester) => tester
    .widget<FlapBoard>(find.byKey(const ValueKey('daily-countdown')))
    .text;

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
    testWidgets('heading, five numbered frames, three facts, Başla', (
      tester,
    ) async {
      await openWith(tester, makeDailyStatus());
      expect(find.text('18 Kasım Çarşamba'), findsOneWidget);
      expect(find.text('Günlük oyun'), findsOneWidget);
      expect(
        find.text('Herkese aynı 5 kare. Günde tek hakkın var.'),
        findsOneWidget,
      );
      for (var n = 1; n <= 5; n++) {
        expect(find.text('$n'), findsOneWidget);
      }
      for (final t in [
        '5 kare',
        'en çok 50.000 puan',
        '2 dakika',
        'her kare için',
        'İpucu yok',
        'herkes eşit',
        'Başla',
        'Bugünün oyunu için kalan süre',
        'Serbest oyna',
      ]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      expect(find.byType(InlineScoreBar), findsNothing);
      expect(find.textContaining('kare tamamlandı'), findsNothing);
    });

    testWidgets(
      'no photo: no Image widget, no image URL, only the status call',
      (tester) async {
        await openWith(tester, makeDailyStatus());
        expect(find.byType(Image), findsNothing);
        expect(find.byType(RawImage), findsNothing);
        expect(find.byType(DailyFrame), findsNWidgets(5));
        expect(env.api.calls, ['getDailyStatus']);
      },
    );

    testWidgets('English date and texts', (tester) async {
      env = PlayEnv(
        locale: const Locale('en'),
        initialLocation: AppRoutes.daily,
      );
      await openWith(tester, makeDailyStatus());
      expect(find.text('Wednesday, 18 November'), findsOneWidget);
      expect(find.text('Daily game'), findsOneWidget);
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
    testWidgets('progress line, scores on the played frames, Devam et', (
      tester,
    ) async {
      await openWith(tester, inProgress());
      expect(find.text('2 / 5 kare tamamlandı'), findsOneWidget);
      expect(find.text('8.300'), findsOneWidget);
      expect(find.text('9.750'), findsOneWidget);
      expect(find.byType(InlineScoreBar), findsNWidgets(4));
      // The rest still shows its number.
      expect(find.text('3'), findsOneWidget);
      expect(find.text('5'), findsOneWidget);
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
    testWidgets('total, frame scores, buttons and the countdown', (
      tester,
    ) async {
      await openWith(tester, completed());
      expect(find.text('Bugünkü puanın'), findsOneWidget);
      expect(
        tester
            .widget<FlapBoard>(find.byKey(const ValueKey('daily-total')))
            .text,
        '31.050',
      );
      expect(find.byType(InlineScoreBar), findsNWidgets(10));
      expect(find.text('Yıl'), findsNWidgets(5));
      expect(find.text('Yer'), findsNWidgets(5));
      expect(find.text('Bugünlük bu kadar'), findsOneWidget);
      expect(
        find.text(
          'En iyi karen 2. kare, 9.750 puan. Yarın 5 yeni fotoğraf var.',
        ),
        findsOneWidget,
      );
      expect(find.text('Sonucu paylaş'), findsOneWidget);
      expect(find.text('Cevapları gör'), findsOneWidget);
      expect(find.text('Sonraki oyuna kalan süre'), findsOneWidget);
      expect(find.text('Beklerken serbest oyna'), findsOneWidget);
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
          startsWith('PastPin · Günlük · 18 Kasım\n31.050 / 50.000'),
        );
        expect(text, contains('Yıl 🟨🟨🟪⬛🟨'));
        expect(text, contains('Konum 🟨🟨🟦⬛🟦'));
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
      expect(_countdown(tester), '01:00:00');
      env.clock.advance(const Duration(seconds: 61));
      env.ticker.tick();
      await tester.pump();
      expect(_countdown(tester), '00:58:59');
    });

    testWidgets('at zero the status is read again, once', (tester) async {
      final serverNow = t0.add(const Duration(minutes: 3));
      env.api.dailyStatuses.addAll([
        skewed(next: serverNow.add(const Duration(seconds: 30))),
        makeDailyStatus(date: '2026-11-19'),
      ]);
      await env.open(tester);
      expect(env.api.dailyStatusCalls, 1);
      expect(_countdown(tester), '00:00:30');

      env.clock.advance(const Duration(seconds: 31));
      env.ticker.tick();
      await env.settle(tester);
      expect(env.api.dailyStatusCalls, 2);
      // The new day: not started, new date.
      expect(find.text('19 Kasım Perşembe'), findsOneWidget);
      expect(find.text('Başla'), findsOneWidget);

      env.ticker.tick();
      env.ticker.tick();
      await env.settle(tester);
      expect(env.api.dailyStatusCalls, 2);
    });
  });

  group('loading and errors', () {
    testWidgets('empty frames while loading', (tester) async {
      env.api.dailyStatusGate = Completer();
      env.api.dailyStatuses.add(makeDailyStatus());
      await tester.pumpWidget(env.app());
      await tester.pump();
      expect(
        find.bySemanticsLabel(RegExp('Günlük durum yükleniyor')),
        findsWidgets,
      );
      expect(find.byType(DailyFrame), findsNWidgets(5));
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

    testWidgets('the logo leaves for the static home page', (tester) async {
      await openWith(tester, makeDailyStatus());
      await tester.tap(find.bySemanticsLabel('PastPin'));
      await env.settle(tester);
      expect(env.homeOpened, 1);
    });

    testWidgets('Serbest oyna under the countdown opens /oyna', (tester) async {
      await openWith(tester, makeDailyStatus());
      await tester.tap(find.text('Serbest oyna'));
      await env.settle(tester);
      expect(env.path, AppRoutes.play);
    });
  });

  group('layout', () {
    final states = <String, DailyStatus Function()>{
      'not started': () => makeDailyStatus(),
      'in progress': inProgress,
      'completed': completed,
    };
    double room(WidgetTester tester) => tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .maxScrollExtent;

    // Every listed size shows the whole page without scrolling.
    for (final size in const [
      Size(360, 740),
      Size(390, 664),
      Size(390, 844),
      Size(768, 1024),
      Size(900, 650),
      Size(1024, 768),
      Size(1440, 900),
      Size(1536, 730),
      Size(1920, 910),
    ]) {
      for (final e in states.entries) {
        testWidgets('${size.width.toInt()}x${size.height.toInt()} ${e.key}: '
            'fits without scrolling', (tester) async {
          await openWith(tester, e.value(), size: size);
          expect(tester.takeException(), isNull);
          expect(room(tester), 0);
        });
      }
    }

    for (final size in const [Size(390, 664), Size(360, 740)]) {
      testWidgets('completed at ${size.width.toInt()}x${size.height.toInt()}: '
          'both buttons are whole above the countdown', (tester) async {
        await openWith(tester, completed(), size: size);
        // The countdown bar: its flaps are centred in it.
        final bar =
            tester
                .getRect(find.byKey(const ValueKey('daily-countdown')))
                .center
                .dy -
            AppPageSizes.dailyBarPhone / 2;
        for (final label in ['Sonucu paylaş', 'Cevapları gör']) {
          final button = tester.getRect(find.widgetWithText(AppButton, label));
          expect(button.bottom, lessThanOrEqualTo(bar), reason: label);
          expect(button.height, greaterThanOrEqualTo(44), reason: label);
        }
      });
    }

    testWidgets('a low landscape phone scrolls, no overflow', (tester) async {
      await openWith(tester, completed(), size: const Size(844, 390));
      expect(tester.takeException(), isNull);
      expect(room(tester), greaterThan(0));
    });
  });
}
