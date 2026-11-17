import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/app/app_router.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/game_models.dart';
import 'package:histoguessr/core/widgets/app_button.dart';
import 'package:histoguessr/core/widgets/select_chip.dart';
import 'package:histoguessr/core/widgets/skeleton_box.dart';
import 'package:histoguessr/features/play_setup/play_setup_state.dart';

import '../../helpers/fake_game_api.dart';
import '../../helpers/golden_helpers.dart' show loadGoldenFonts;
import '../guess/guess_test_app.dart';
import 'play_setup_test_env.dart';

Finder _c(String label) => find.widgetWithText(SelectChip, label);

Finder _chip(String start) => find.bySemanticsLabel(RegExp('^$start'));

void main() {
  setUpAll(loadGoldenFonts);

  late PlayEnv env;
  setUp(() => env = PlayEnv());

  /// Waits out the 300 ms debounce and the count request.
  Future<void> countSettles(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 20));
  }

  group('content', () {
    testWidgets('title, tabs, cards and chips from the server lists', (
      tester,
    ) async {
      await env.open(tester);
      expect(find.text('Serbest Oyun'), findsOneWidget);
      expect(
        find.text('Dönemi, bölgeyi ve görsel türünü seç. Her oyun 5 tur.'),
        findsOneWidget,
      );
      expect(env.api.calls, contains('getFilterOptions'));
      for (final t in [
        'Dönem',
        'Birden fazla seçebilirsin',
        'Bölge',
        'Görsel türü',
        'Tur süresi',
        'Oyun özeti',
        'AI canlandırmalar oyunda her zaman etiketlenir.',
      ]) {
        expect(find.text(t), findsWidgets, reason: t);
      }
      // 1 "all" + 6 eras, 1 world + 7 regions, 3 kinds, 4 times.
      for (final label in [
        'Tüm dönemler',
        'Antik',
        'Orta Çağ',
        'Erken modern',
        '19. yüzyıl',
        '1900–1950',
        '1950–bugün',
        'Dünya',
        'Türkiye',
        'Avrupa',
        'Orta Doğu',
        'Asya',
        'Afrika',
        'Amerika',
        'Okyanusya',
        'Hepsi',
        'Sadece gerçek',
        'Sadece AI',
        'Süresiz',
        '2 dakika',
        '1 dakika',
        '30 saniye',
      ]) {
        expect(find.text(label), findsWidgets, reason: label);
      }
      expect(find.text('MÖ 3000–500'), findsOneWidget);
      expect(find.text('1500–1800'), findsOneWidget);
    });

    testWidgets('only the eras the server lists are shown', (tester) async {
      env.api.options = const FilterOptions(
        eraIds: ['medieval', 'modern'],
        regionIds: ['asia'],
      );
      await env.open(tester);
      expect(find.text('Orta Çağ'), findsOneWidget);
      expect(find.text('Antik'), findsNothing);
      expect(find.text('Asya'), findsOneWidget);
      expect(find.text('Avrupa'), findsNothing);
    });

    testWidgets('English texts', (tester) async {
      env = PlayEnv(locale: const Locale('en'));
      await env.open(tester);
      expect(find.text('Free Play'), findsOneWidget);
      expect(find.text('Middle Ages'), findsOneWidget);
      expect(find.text('3000–500 BC'), findsOneWidget);
      expect(find.text('World'), findsWidgets);
      expect(find.text('Start game'), findsOneWidget);
      expect(
        find.text('There are 42 images in the pool for these filters.'),
        findsOneWidget,
      );
    });

    testWidgets('default summary and the pool count', (tester) async {
      await env.open(tester);
      expect(find.text('Tüm dönemler'), findsNWidgets(2)); // chip + summary
      expect(find.text('50.000'), findsOneWidget);
      expect(
        find.text('Bu filtrelerle havuzda 42 görsel var.'),
        findsOneWidget,
      );
      expect(isEnabled(tester, 'Oyunu başlat'), isTrue);
    });

    testWidgets('the list request failing shows an error with retry', (
      tester,
    ) async {
      env.api.optionsError = const NetworkError();
      await env.open(tester);
      expect(find.text('Filtre listesi yüklenemedi.'), findsOneWidget);
      env.api.optionsError = null;
      await tester.tap(find.text('Tekrar dene'));
      await env.settle(tester);
      expect(find.text('Antik'), findsOneWidget);
    });

    testWidgets('chips are skeletons while the lists load', (tester) async {
      env.api.optionsGate = Completer();
      await tester.pumpWidget(env.app());
      await tester.pump();
      expect(find.byType(SkeletonBox), findsWidgets);
      expect(find.text('Antik'), findsNothing);
      env.api.optionsGate!.complete();
      await env.settle(tester);
      expect(find.text('Antik'), findsOneWidget);
    });
  });

  group('choices', () {
    testWidgets('eras are a multi-select; "Tüm dönemler" clears', (
      tester,
    ) async {
      await env.open(tester);
      await tester.tap(_c('Antik'));
      await tester.pump();
      await tester.tap(_c('Orta Çağ'));
      await tester.pump();
      expect(find.text('Antik, Orta Çağ'), findsOneWidget);
      expect(find.text('Tüm dönemler'), findsOneWidget, reason: 'chip only');

      await tester.tap(_c('Antik'));
      await tester.pump();
      expect(find.text('Orta Çağ'), findsNWidgets(2)); // chip + summary

      await tester.tap(_c('Tüm dönemler'));
      await tester.pump();
      expect(find.text('Tüm dönemler'), findsNWidgets(2));
      await countSettles(tester);
    });

    testWidgets('unselecting the last era returns to "Tüm dönemler"', (
      tester,
    ) async {
      await env.open(tester);
      await tester.tap(_c('Antik'));
      await tester.pump();
      await tester.tap(_c('Antik'));
      await tester.pump();
      expect(find.text('Tüm dönemler'), findsNWidgets(2));
      await countSettles(tester);
    });

    testWidgets('region, kind and time update the summary', (tester) async {
      await env.open(tester);
      await tester.tap(_c('Türkiye'));
      await tester.tap(_c('Sadece AI'));
      await tester.tap(_c('30 saniye'));
      await tester.pump();
      expect(find.text('Türkiye'), findsNWidgets(2));
      expect(find.text('Sadece AI'), findsNWidgets(2));
      expect(find.text('30 saniye'), findsNWidgets(2));
      await countSettles(tester);
    });

    testWidgets('chips expose toggle / radio semantics', (tester) async {
      final handle = tester.ensureSemantics();
      await env.open(tester);
      expect(
        tester.getSemantics(_chip('Tüm dönemler')),
        isSemantics(
          label: 'Tüm dönemler',
          isButton: true,
          hasToggledState: true,
          isToggled: true,
        ),
      );
      await tester.tap(_c('Antik'));
      await tester.pump();
      expect(
        tester.getSemantics(_chip('Antik')),
        isSemantics(
          label: 'Antik MÖ 3000–500',
          isButton: true,
          hasToggledState: true,
          isToggled: true,
        ),
      );
      expect(
        tester.getSemantics(_chip('Tüm dönemler')),
        isSemantics(
          label: 'Tüm dönemler',
          isButton: true,
          hasToggledState: true,
          isToggled: false,
        ),
      );
      expect(
        tester.getSemantics(_chip('Dünya')),
        isSemantics(
          label: 'Dünya',
          hasCheckedState: true,
          isChecked: true,
          isInMutuallyExclusiveGroup: true,
        ),
      );
      await countSettles(tester);
      handle.dispose();
    });

    testWidgets('a chip works from the keyboard (Tab, Enter)', (tester) async {
      await env.open(tester);
      for (var i = 0; i < 30; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final ctx = FocusManager.instance.primaryFocus?.context;
        if (ctx != null &&
            find
                .descendant(
                  of: find.byElementPredicate((e) => e == ctx),
                  matching: find.text('Antik'),
                )
                .evaluate()
                .isNotEmpty) {
          break;
        }
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(find.text('Antik, Orta Çağ'), findsNothing);
      expect(env.storage.saves.last.eraIds, ['ancient']);
      await countSettles(tester);
    });
  });

  group('pool count', () {
    testWidgets('changing a filter shows a skeleton, then the new number', (
      tester,
    ) async {
      env.api.countFor = (f) =>
          FreeGameCount(count: f.regionId == null ? 42 : 1234, enough: true);
      await env.open(tester);
      await tester.tap(_c('Avrupa'));
      await tester.pump();
      expect(find.byType(SkeletonBox), findsOneWidget);
      expect(find.textContaining('görsel var'), findsNothing);
      await countSettles(tester);
      expect(
        find.text('Bu filtrelerle havuzda 1.234 görsel var.'),
        findsOneWidget,
      );
    });

    testWidgets('fewer than 5: warning text and the start button is off', (
      tester,
    ) async {
      env.api.countFor = (f) =>
          FreeGameCount(count: f.kind == 'ai' ? 3 : 42, enough: f.kind != 'ai');
      await env.open(tester);
      await tester.tap(_c('Sadece AI'));
      await countSettles(tester);
      expect(
        find.text(
          'Bu filtrelerle oyun için yeterli görsel yok. Filtreleri genişlet.',
        ),
        findsOneWidget,
      );
      expect(isEnabled(tester, 'Oyunu başlat'), isFalse);
      await tester.tap(_c('Hepsi'));
      await countSettles(tester);
      expect(isEnabled(tester, 'Oyunu başlat'), isTrue);
    });

    testWidgets('a failed count shows a message and blocks starting', (
      tester,
    ) async {
      env.api.counts.add(const NetworkError());
      await env.open(tester);
      expect(find.textContaining('Görsel sayısı alınamadı'), findsOneWidget);
      expect(isEnabled(tester, 'Oyunu başlat'), isFalse);
    });
  });

  group('remembering', () {
    testWidgets('saved choices are applied on open', (tester) async {
      env = PlayEnv(
        saved: const PlaySetup(
          eraIds: ['early_modern'],
          regionId: 'asia',
          kind: PlayKind.real,
          time: PlayTime.oneMinute,
        ),
      );
      await env.open(tester);
      expect(find.text('Erken modern'), findsNWidgets(2)); // chip + summary
      expect(find.text('Asya'), findsNWidgets(2));
      expect(find.text('Sadece gerçek'), findsNWidgets(2));
      expect(find.text('1 dakika'), findsNWidgets(2));
      expect(env.api.countedFilters.first.eraIds, ['early_modern']);
    });

    testWidgets('a change is written to storage', (tester) async {
      await env.open(tester);
      await tester.tap(_c('Okyanusya'));
      await tester.pump();
      expect(env.storage.saves.last.regionId, 'oceania');
      await countSettles(tester);
    });
  });

  group('starting', () {
    testWidgets('start creates the game with the filters and opens it', (
      tester,
    ) async {
      env.api.createdGames.add(createdFree('g2'));
      env.api.startRounds.add(makeStart(makeRound()));
      await env.open(tester);
      await tester.tap(_c('Orta Çağ'));
      await tester.tap(_c('Avrupa'));
      await tester.tap(_c('2 dakika'));
      await countSettles(tester);
      await tester.tap(find.text('Oyunu başlat'));
      await env.settle(tester);
      expect(env.api.createdFilters.single.eraIds, ['medieval']);
      expect(env.api.createdFilters.single.regionId, 'europe');
      expect(env.api.createdTimeLimits.single, 120);
      expect(env.path, '/oyun/g2');
      expect(find.text('Ne zaman?'), findsOneWidget);
    });

    testWidgets('a second tap while creating does nothing', (tester) async {
      env.api.createGate = Completer();
      env.api.createdGames.add(createdFree('g2'));
      env.api.startRounds.add(makeStart(makeRound()));
      await env.open(tester);
      await tester.tap(find.text('Oyunu başlat'));
      await tester.pump();
      expect(find.text('Oyun hazırlanıyor'), findsOneWidget);
      expect(isEnabled(tester, 'Oyun hazırlanıyor'), isFalse);
      await tester.tap(find.text('Oyun hazırlanıyor'), warnIfMissed: false);
      env.api.createGate!.complete();
      await env.settle(tester);
      expect(env.api.calls.where((c) => c == 'createFreeGame'), hasLength(1));
    });

    testWidgets('NotEnoughImages shows its message and stays on the page', (
      tester,
    ) async {
      env.api.createdGames.add(const NotEnoughImages());
      await env.open(tester);
      await tester.tap(find.text('Oyunu başlat'));
      await env.settle(tester);
      expect(
        find.text('Bu filtreyle yeterli görsel yok. Filtreleri genişletin.'),
        findsOneWidget,
      );
      expect(env.path, AppRoutes.play);
      expect(isEnabled(tester, 'Oyunu başlat'), isTrue);
    });

    testWidgets('a network error shows its message', (tester) async {
      env.api.createdGames.add(const NetworkError());
      await env.open(tester);
      await tester.tap(find.text('Oyunu başlat'));
      await env.settle(tester);
      expect(find.textContaining('Bağlantı kurulamadı'), findsOneWidget);
    });
  });

  group('daily tab', () {
    testWidgets('the Günlük tab starts the daily game and opens it', (
      tester,
    ) async {
      env.api.dailyGames.add(dailyGame('d1'));
      env.api.startRounds.add(makeStart(makeRound()));
      await env.open(tester);
      await tester.tap(find.text('Günlük').last);
      await env.settle(tester);
      expect(env.api.calls, contains('startDailyGame'));
      expect(env.path, '/oyun/d1');
    });

    testWidgets('the Günlük link in the header does the same', (tester) async {
      env.api.dailyGames.add(dailyGame('d2'));
      env.api.startRounds.add(makeStart(makeRound()));
      await env.open(tester);
      await tester.tap(find.text('Günlük').first);
      await env.settle(tester);
      expect(env.path, '/oyun/d2');
    });

    testWidgets('a daily error is shown', (tester) async {
      env.api.dailyGames.add(const NotEnoughImages());
      await env.open(tester);
      await tester.tap(find.text('Günlük').last);
      await env.settle(tester);
      expect(env.path, AppRoutes.play);
      expect(find.textContaining('yeterli görsel yok'), findsOneWidget);
    });
  });

  group('routing', () {
    testWidgets('"/" forwards to /oyna when there is no DEV_PAGE', (
      tester,
    ) async {
      env = PlayEnv(initialLocation: AppRoutes.home, redirectHome: true);
      await env.open(tester);
      expect(env.path, AppRoutes.play);
      expect(find.text('Serbest Oyun'), findsOneWidget);
      expect(find.text('home page'), findsNothing);
    });

    testWidgets('"/" stays the dev home with a DEV_PAGE', (tester) async {
      env = PlayEnv(initialLocation: AppRoutes.home);
      await env.open(tester);
      expect(find.text('home page'), findsOneWidget);
    });

    testWidgets('the logo opens /oyna', (tester) async {
      await env.open(tester);
      await tester.tap(find.bySemanticsLabel('HistoGuessr'));
      await env.settle(tester);
      expect(env.path, AppRoutes.play);
    });
  });

  group('layout', () {
    for (final width in [360.0, 400.0, 800.0]) {
      testWidgets('${width.toInt()} px: one column, no overflow', (
        tester,
      ) async {
        await env.open(tester, size: Size(width, 2200));
        expect(tester.takeException(), isNull);
        final start = tester.getRect(find.text('Oyunu başlat'));
        final era = tester.getRect(find.text('Antik'));
        expect(start.top, greaterThan(era.bottom), reason: 'summary below');
        expect(find.text('Oyunu başlat'), findsOneWidget);
      });
    }

    testWidgets('1440x900: no page scrolling, start button visible', (
      tester,
    ) async {
      await env.open(tester);
      final scroll = tester.state<ScrollableState>(
        find.byType(Scrollable).first,
      );
      expect(scroll.position.maxScrollExtent, 0);
      final button = tester.getRect(buttonLabeled('Oyunu başlat'));
      expect(button.bottom, lessThanOrEqualTo(900));
      expect(button.height, 56);
      expect(tester.takeException(), isNull);
    });

    for (final size in [
      const Size(1920, 910),
      const Size(1440, 800),
      const Size(1440, 740),
    ]) {
      testWidgets('${size.width.toInt()}x${size.height.toInt()}: no scrolling, '
          'chips stay 44 px', (tester) async {
        await env.open(tester, size: size);
        final scroll = tester.state<ScrollableState>(
          find.byType(Scrollable).first,
        );
        expect(scroll.position.maxScrollExtent, 0);
        expect(tester.takeException(), isNull);
        for (final c in ['Antik', 'Dünya', 'Hepsi', 'Süresiz']) {
          expect(
            tester.getSize(_c(c)).height,
            greaterThanOrEqualTo(44),
            reason: c,
          );
        }
        expect(
          tester.getRect(find.text('Sadece AI')).bottom,
          lessThanOrEqualTo(size.height),
        );
      });
    }

    testWidgets('eras and regions are laid out in the server order', (
      tester,
    ) async {
      await env.open(tester);
      double x(String label) => tester.getTopLeft(_c(label)).dx;
      double y(String label) => tester.getTopLeft(_c(label)).dy;
      // Eras: chronological, wrapping left-to-right, top-to-bottom.
      final eras = [
        'Tüm dönemler',
        'Antik',
        'Orta Çağ',
        'Erken modern',
        '19. yüzyıl',
        '1900–1950',
        '1950–bugün',
      ];
      for (var i = 1; i < eras.length; i++) {
        final before =
            y(eras[i]) > y(eras[i - 1]) ||
            (y(eras[i]) == y(eras[i - 1]) && x(eras[i]) > x(eras[i - 1]));
        expect(before, isTrue, reason: '${eras[i - 1]} before ${eras[i]}');
      }
      final regions = [
        'Dünya',
        'Türkiye',
        'Avrupa',
        'Orta Doğu',
        'Asya',
        'Afrika',
        'Amerika',
        'Okyanusya',
      ];
      for (var i = 1; i < regions.length; i++) {
        expect(
          x(regions[i]),
          greaterThan(x(regions[i - 1])),
          reason: '${regions[i - 1]} before ${regions[i]}',
        );
      }
    });

    testWidgets('two columns at 1440: summary on the right, 380 wide', (
      tester,
    ) async {
      await env.open(tester);
      final title = tester.getRect(find.text('Oyun özeti'));
      final era = tester.getRect(find.text('Antik'));
      expect(title.left, greaterThan(era.right));
      final btn = tester.getRect(find.byType(AppButton).last);
      expect(btn.width, 380 - 48 - 2, reason: 'card minus padding and border');
    });
  });
}
