import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:histoguessr/app/app_router.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/game_models.dart';
import 'package:histoguessr/core/api/models/round_models.dart';
import 'package:histoguessr/core/game/game_rules.dart';
import 'package:histoguessr/core/layout/form_factor.dart';
import 'package:histoguessr/core/layout/safe_insets.dart';
import 'package:histoguessr/core/widgets/phone_action_row.dart';
import 'package:histoguessr/core/widgets/interactive_surface.dart';
import 'package:histoguessr/core/widgets/app_button.dart';
import 'package:histoguessr/core/widgets/flap_number.dart';
import 'package:histoguessr/core/widgets/phone_photo.dart';
import 'package:histoguessr/core/widgets/phone_tabs.dart';
import 'package:histoguessr/features/guess/guess_controller.dart';
import 'package:histoguessr/features/guess/guess_screen.dart';
import 'package:histoguessr/features/guess/mobile/mobile_guess_view.dart';
import 'package:histoguessr/features/guess/mobile/mobile_hints_sheet.dart';
import 'package:histoguessr/features/guess/mobile/phone_result_view.dart';

import '../play_setup/play_setup_test_env.dart';
import '../../helpers/fake_game_api.dart';
import '../../helpers/golden_helpers.dart' show loadGoldenFonts;
import '../../helpers/tap_target_audit.dart';
import 'guess_test_app.dart';

/// Phone and tablet layout of the guess / round result screens (A9.1a).
void main() {
  setUpAll(loadGoldenFonts);

  late GuessTestEnv env;
  setUp(() => env = GuessTestEnv());

  Future<void> settle(WidgetTester tester, [int frames = 6]) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  Future<void> openPlaying(
    WidgetTester tester,
    Size size, {
    List<HintCard> hints = const [],
    int hintsAvailable = 3,
    bool daily = false,
  }) async {
    if (daily) {
      env.api.meta = const GameMeta(
        isDaily: true,
        dailyDate: '2026-11-17',
        regionId: null,
      );
    }
    env.api.startRounds.add(
      makeStart(
        makeRound(
          number: 2,
          hints: hints,
          hintsAvailable: daily ? 0 : hintsAvailable,
        ),
        game: makeGame(total: 6969, played: 1),
      ),
    );
    await env.pump(tester, size: size);
  }

  /// Drops the pin (map tab) and submits; leaves the result on screen.
  Future<void> toResult(
    WidgetTester tester, {
    int hintPenalty = 0,
    int guessYear = 1900,
  }) async {
    await tester.tap(find.text('Nerede?'));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('fake-map')));
    await settle(tester);
    env.api.guessResults.add(
      makeResult(
        number: 2,
        yearScore: 2954,
        locationScore: 4015,
        guessYear: guessYear,
        yearMin: 1905,
        yearMax: 1905,
        distanceKm: 329,
        hintPenalty: hintPenalty,
        author: 'Ara Güler',
        license: 'CC BY-SA 4.0',
        game: makeGame(total: 12600, played: 2),
      ),
    );
    await tester.tap(find.text('Tahmin et'));
    await settle(tester);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 50));
  }

  /// A bottom sheet slides in / out over ~250 ms.
  Future<void> openSheet(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  bool primaryEnabled(WidgetTester tester) {
    final w = tester.widget(find.byKey(const ValueKey('mobile-submit')));
    return w is AppButton
        ? w.onPressed != null
        : (w as InteractiveSurface).onTap != null;
  }

  String flapText(WidgetTester tester, String key) =>
      tester.widget<FlapNumber>(find.byKey(ValueKey(key))).text;

  group('form factor rule', () {
    test('width < 900 is mobile portrait; height < 500 is landscape', () {
      GuessFormFactor f(double w, double h) =>
          GuessFormFactor.forSize(Size(w, h));
      expect(f(360, 740), GuessFormFactor.mobilePortrait);
      expect(f(390, 844), GuessFormFactor.mobilePortrait);
      expect(f(768, 1024), GuessFormFactor.mobilePortrait);
      expect(f(899, 700), GuessFormFactor.mobilePortrait);
      expect(f(844, 390), GuessFormFactor.mobileLandscape);
      // Wide phones sideways must NOT fall to the desktop layout.
      expect(f(932, 430), GuessFormFactor.mobileLandscape);
      expect(f(960, 499), GuessFormFactor.mobileLandscape);
      expect(f(1440, 900), GuessFormFactor.desktop);
      expect(f(1920, 910), GuessFormFactor.desktop);
      expect(f(1366, 650), GuessFormFactor.desktop);
      expect(f(1366, 500), GuessFormFactor.desktop);
      expect(f(900, 600), GuessFormFactor.desktop);
    });
  });

  group('no overflow, page does not scroll', () {
    const mobileSizes = <String, Size>{
      '360x640': Size(360, 640),
      '360x740': Size(360, 740),
      '390x844': Size(390, 844),
      '768x1024': Size(768, 1024),
      'landscape 844x390': Size(844, 390),
      'landscape 932x430': Size(932, 430),
    };
    const desktopSizes = <String, Size>{
      '1440x900': Size(1440, 900),
      '1920x910': Size(1920, 910),
    };

    testWidgets('a low phone (390x664): the gap costs the photo little', (
      tester,
    ) async {
      await openPlaying(tester, const Size(390, 664));
      final year = tester.getRect(
        find.byKey(const ValueKey('phone-year-flaps')),
      );
      final thumb = tester.getRect(
        find.byKey(const ValueKey('dock-year-slider-paint')),
      );
      expect(thumb.top - year.bottom, greaterThanOrEqualTo(6));
      // 276 px before A12.4c.
      expect(tester.getSize(find.byType(PhonePhoto)).height, 270);
    });

    for (final e in mobileSizes.entries) {
      testWidgets('guessing at ${e.key}', (tester) async {
        await openPlaying(tester, e.value, hints: [hintCard(1)]);
        expect(tester.takeException(), isNull);
        expect(find.byType(MobileGuessView), findsOneWidget);
        // The submit row stays inside the window.
        final submit = tester.getRect(find.byType(PhoneActionRow));
        expect(submit.bottom, lessThanOrEqualTo(e.value.height + 0.01));
        expect(submit.left, greaterThanOrEqualTo(0));
        expect(submit.right, lessThanOrEqualTo(e.value.width + 0.01));
        // The whole year group (leaves, slider, steps) fits, nothing
        // scrolls (also sideways, A12.2).
        final steps = tester.getRect(buttonLabeled('+10'));
        expect(steps.bottom, lessThanOrEqualTo(submit.top + 0.01));
        final year = tester.getRect(
          find.byKey(const ValueKey('phone-year-flaps')),
        );
        expect(year.top, greaterThanOrEqualTo(0));
        // The slider thumb (as tall as the slider) never touches the leaves.
        final thumb = tester.getRect(
          find.byKey(const ValueKey('dock-year-slider-paint')),
        );
        expect(thumb.top - year.bottom, greaterThanOrEqualTo(6));
        // The year card is reachable on the first tab.
        expect(find.text('Tahmin et'), findsOneWidget);
        // Map tab too.
        await tester.tap(find.text('Nerede?'));
        await settle(tester);
        expect(tester.takeException(), isNull);
      });

      testWidgets('result at ${e.key}', (tester) async {
        await openPlaying(tester, e.value, hints: [hintCard(1), hintCard(2)]);
        await toResult(tester, hintPenalty: 1000);
        expect(tester.takeException(), isNull);
        expect(find.byType(PhoneResultView), findsOneWidget);
        final bar = tester.getRect(find.byType(PhoneActionRow));
        expect(bar.bottom, lessThanOrEqualTo(e.value.height + 0.01));
        expect(find.text('Sonraki tur'), findsOneWidget);
      });
    }

    for (final e in desktopSizes.entries) {
      testWidgets('desktop ${e.key} keeps the desktop layout', (tester) async {
        await openPlaying(tester, e.value);
        expect(tester.takeException(), isNull);
        expect(find.byType(MobileGuessView), findsNothing);
        expect(find.byKey(const ValueKey('film-frame')), findsOneWidget);
      });
    }
  });

  group('tap targets are at least 44 px (A9.1b audit)', () {
    for (final size in const [
      Size(360, 740),
      Size(390, 844),
      Size(768, 1024),
      Size(932, 430),
    ]) {
      final at = '${size.width.toInt()}x${size.height.toInt()}';
      testWidgets('guessing, both tabs, $at', (tester) async {
        final handle = tester.ensureSemantics();
        await openPlaying(tester, size, hints: [hintCard(1)]);
        expect(smallTapTargets(tester), isEmpty);
        await tester.tap(find.text('Nerede?'));
        await settle(tester);
        expect(smallTapTargets(tester), isEmpty);
        handle.dispose();
      });

      testWidgets('result, $at', (tester) async {
        final handle = tester.ensureSemantics();
        await openPlaying(tester, size, hints: [hintCard(1)]);
        await toResult(tester);
        expect(smallTapTargets(tester), isEmpty);
        handle.dispose();
      });
    }
  });

  group('guess screen', () {
    testWidgets('the photo gets the height, controls are small (A12.4b)', (
      tester,
    ) async {
      await openPlaying(tester, const Size(390, 844));
      expect(find.bySemanticsLabel('Tur 2 / 5'), findsOneWidget);
      expect(flapText(tester, 'phone-score-flaps'), '6.969');
      expect(find.text('Ne zaman?'), findsOneWidget);
      expect(find.text('Nerede?'), findsOneWidget);
      expect(find.text('MS'), findsOneWidget);
      expect(flapText(tester, 'phone-year-flaps'), '1900');
      // Almost half of a 390x844 phone (it was 250 px), edge to edge.
      final photo = tester.getRect(find.byType(PhonePhoto));
      expect(photo.height, greaterThan(844 * 0.47));
      expect(photo.width, 390);
      // The photo ends where the tabs start: no dead area between them.
      final tabs = tester.getRect(find.byType(PhoneTabs));
      expect(tabs.top - photo.bottom, inInclusiveRange(0, 12));
      expect(tabs.height, lessThanOrEqualTo(54));
      final submit = tester.getSize(
        find.byKey(const ValueKey('mobile-submit')),
      );
      expect(submit.height, 56);
      expect(
        tester.getSize(buttonLabeled('−10')).height,
        greaterThanOrEqualTo(44),
      );
      // "?" over the photo, full-screen button bottom right.
      expect(find.byKey(const ValueKey('photo-fullscreen')), findsOneWidget);
      expect(find.bySemanticsLabel('Nasıl oynanır?'), findsOneWidget);
    });

    testWidgets('tab switch keeps the single map instance', (tester) async {
      await openPlaying(tester, const Size(390, 844));
      final mapFinder = find.byKey(
        const ValueKey('fake-map'),
        skipOffstage: false,
      );
      final before = tester.element(mapFinder);
      await tester.tap(find.text('Nerede?'));
      await settle(tester);
      await tester.tap(find.text('Ne zaman?'));
      await settle(tester);
      await tester.tap(find.text('Nerede?'));
      await settle(tester);
      expect(identical(tester.element(mapFinder), before), isTrue);
    });

    testWidgets('submit needs a pin; pin shows in the tab', (tester) async {
      await openPlaying(tester, const Size(390, 844));
      expect(primaryEnabled(tester), isFalse);
      await tester.tap(find.text('Nerede?'));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('fake-map')));
      await settle(tester);
      expect(primaryEnabled(tester), isTrue);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('phone-place'))).data,
        '41.05° K, 29.01° D',
      );
    });

    testWidgets('the map button opens the SAME map full screen', (
      tester,
    ) async {
      await openPlaying(tester, const Size(390, 844));
      await tester.tap(find.text('Nerede?'));
      await settle(tester);
      final map = find.byKey(const ValueKey('fake-map'));
      final before = tester.element(map);
      final small = tester.getSize(map);
      // No +/- on the small map (pinch).
      expect(find.bySemanticsLabel('Yakınlaştır'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('phone-map-open')));
      await settle(tester);
      expect(identical(tester.element(map), before), isTrue);
      expect(tester.getSize(map).height, greaterThan(small.height * 2));
      expect(env.probe.instances, 1);
      // The pin can be placed there, and the clock stays on top.
      await tester.tap(map);
      await settle(tester);
      expect(find.byKey(const ValueKey('phone-score-flaps')), findsOneWidget);
      // +/- buttons are 44 px touch targets.
      final plus = find.bySemanticsLabel('Yakınlaştır');
      expect(plus, findsWidgets);
      expect(tester.getSize(plus.first).shortestSide, greaterThanOrEqualTo(44));
      await tester.tap(find.byKey(const ValueKey('phone-map-shrink')));
      await settle(tester);
      expect(identical(tester.element(map), before), isTrue);
      expect(tester.getSize(map), small);
      expect(primaryEnabled(tester), isTrue);
    });

    testWidgets('Esc shrinks the full-screen map', (tester) async {
      await openPlaying(tester, const Size(390, 844));
      await tester.tap(find.text('Nerede?'));
      await settle(tester);
      final full = find.byKey(const ValueKey('phone-map-shrink'));
      await tester.tap(find.byKey(const ValueKey('phone-map-open')));
      await settle(tester);
      expect(full, findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      expect(full, findsNothing);
    });

    testWidgets('the browser back key shrinks the map, the game stays', (
      tester,
    ) async {
      final env = PlayEnv(initialLocation: AppRoutes.game('g1'));
      env.api.startRounds.add(makeStart(makeRound()));
      await env.open(tester, size: const Size(390, 844));
      await tester.tap(find.text('Nerede?'));
      await env.settle(tester);
      await tester.tap(find.byKey(const ValueKey('phone-map-open')));
      await env.settle(tester);
      final full = find.byKey(const ValueKey('phone-map-shrink'));
      expect(full, findsOneWidget);
      expect(
        env.router.routerDelegate.currentConfiguration.uri.toString(),
        AppRoutes.gameMap('g1'),
      );
      final screen = tester.state(find.byType(GuessScreen));
      // What the browser does on "back": the previous address again.
      env.router.go(AppRoutes.game('g1'));
      await env.settle(tester);
      expect(full, findsNothing);
      expect(tester.state(find.byType(GuessScreen)), same(screen));
    });

    testWidgets('year step buttons move the year', (tester) async {
      await openPlaying(tester, const Size(390, 844));
      await tester.tap(find.bySemanticsLabel('10 yıl geri'));
      await settle(tester);
      expect(flapText(tester, 'phone-year-flaps'), '1890');
      await tester.tap(find.bySemanticsLabel('1 yıl ileri'));
      await settle(tester);
      expect(flapText(tester, 'phone-year-flaps'), '1891');
    });

    testWidgets('daily game: no hints button', (tester) async {
      await openPlaying(tester, const Size(390, 844), daily: true);
      expect(find.bySemanticsLabel(RegExp('^İpuçları')), findsNothing);
    });

    testWidgets('safe area: the action row sits above the home bar', (
      tester,
    ) async {
      tester.view.viewPadding = const FakeViewPadding(bottom: 34, top: 47);
      tester.view.padding = const FakeViewPadding(bottom: 34, top: 47);
      addTearDown(tester.view.resetViewPadding);
      addTearDown(tester.view.resetPadding);
      await openPlaying(tester, const Size(390, 844));
      final bar = tester.getRect(find.byType(PhoneActionRow));
      expect(bar.bottom, 844);
      final primary = tester.getRect(
        find.byKey(const ValueKey('mobile-submit')),
      );
      // 18 px design padding + 34 px device inset below the button.
      expect(844 - primary.bottom, closeTo(18 + 34, 0.5));
      // The top row starts below the notch inset.
      final top = tester.getRect(
        find.byKey(const ValueKey('phone-round-boxes')),
      );
      expect(top.top, greaterThanOrEqualTo(47));
    });
  });

  group('hints sheet', () {
    testWidgets('opens, reveals a hint with its cost, closes', (tester) async {
      await openPlaying(tester, const Size(390, 844));
      await tester.tap(find.bySemanticsLabel('İpuçları'));
      await openSheet(tester);
      expect(find.text('Sonraki ipucunu aç'), findsOneWidget);
      final cost = '−${GameRules.hintPenaltyPoints}';
      expect(find.text('$cost puan'), findsOneWidget);
      expect(find.textContaining('Henüz ipucu açmadın'), findsOneWidget);

      env.api.reveals.add(
        HintReveal(roundId: 'round-1', hintsRevealed: 1, hint: hintCard(1)),
      );
      await tester.tap(find.text('Sonraki ipucunu aç'));
      await openSheet(tester);
      expect(find.text('Başlık 1'), findsOneWidget);
      expect(env.api.calls.where((c) => c == 'revealHint').length, 1);

      await tester.tap(find.bySemanticsLabel('İpuçlarını kapat'));
      await openSheet(tester);
      expect(find.byType(MobileHintsSheet), findsNothing);
      // The badge on the bulb counts the revealed hints.
      expect(find.byKey(const ValueKey('hint-count-badge')), findsOneWidget);
    });

    testWidgets('three hints disable "reveal next"', (tester) async {
      await openPlaying(
        tester,
        const Size(390, 844),
        hints: [hintCard(1), hintCard(2), hintCard(3)],
      );
      await tester.tap(find.bySemanticsLabel(RegExp('^İpuçları')));
      await openSheet(tester);
      final next = find.text('Sonraki ipucunu aç');
      expect(next, findsOneWidget);
      expect(
        tester.widget<MobileHintsSheet>(find.byType(MobileHintsSheet)),
        isNotNull,
      );
      expect(isEnabled(tester, 'Sonraki ipucunu aç'), isFalse);
    });

    testWidgets('three very long hints scroll inside the sheet, no overflow', (
      tester,
    ) async {
      final long = [
        for (var n = 1; n <= 3; n++)
          HintCard(
            position: n,
            titleTr: 'Çok uzun bir ipucu başlığı numara $n',
            titleEn: 'x',
            bodyTr:
                'Bu ipucunun açıklaması bilerek çok uzun tutuldu; fotoğrafın '
                'çekildiği dönemi, yeri ve kullanılan tekniği ayrıntılı '
                'biçimde anlatan birkaç cümleden oluşuyor ve çok satıra yayılıyor.',
            bodyEn: 'x',
          ),
      ];
      for (final size in const [Size(360, 740), Size(844, 390)]) {
        await openPlaying(tester, size, hints: long);
        await tester.tap(find.bySemanticsLabel(RegExp('^İpuçları')));
        await openSheet(tester);
        expect(tester.takeException(), isNull);
        final sheet = tester.getRect(find.byType(MobileHintsSheet));
        expect(sheet.height, lessThanOrEqualTo(size.height * 0.7 + 1));
        await tester.tap(find.bySemanticsLabel('İpuçlarını kapat'));
        await openSheet(tester);
      }
    });

    testWidgets('submitting closes the sheet', (tester) async {
      await openPlaying(tester, const Size(390, 844));
      await tester.tap(find.text('Nerede?'));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('fake-map')));
      await settle(tester);
      await tester.tap(find.bySemanticsLabel('İpuçları'));
      await openSheet(tester);
      expect(find.byType(MobileHintsSheet), findsOneWidget);
      // The countdown / submit moves the round on while the sheet is open:
      // simulate with the controller through a submit from behind the sheet.
      env.api.guessResults.add(makeResult(number: 2));
      final container = ProviderScope.containerOf(
        tester.element(find.byType(GuessScreen)),
      );
      await container.read(guessControllerProvider('g1').notifier).submit();
      await openSheet(tester);
      expect(find.byType(MobileHintsSheet), findsNothing);
    });

    testWidgets('round result: read-only list of the opened hints', (
      tester,
    ) async {
      await openPlaying(
        tester,
        const Size(390, 844),
        hints: [hintCard(1), hintCard(2)],
      );
      await toResult(tester, hintPenalty: 1000);
      await tester.tap(find.bySemanticsLabel(RegExp('^İpuçları')));
      await openSheet(tester);
      expect(find.text('Başlık 1'), findsOneWidget);
      expect(find.text('Başlık 2'), findsOneWidget);
      expect(find.text('Sonraki ipucunu aç'), findsNothing);
    });
  });

  group('result screen', () {
    testWidgets('shows answer, score, breakdown and the map', (tester) async {
      await openPlaying(tester, const Size(390, 844), hints: [hintCard(1)]);
      await toResult(tester, hintPenalty: 500);
      expect(find.text('Doğru cevap · İstanbul'), findsOneWidget);
      expect(find.textContaining('Galata Köprüsü'), findsOneWidget);
      expect(find.textContaining('Ara Güler'), findsOneWidget);
      expect(
        tester
            .widget<FlapNumber>(find.byKey(const ValueKey('round-score-flaps')))
            .text,
        '6.469', // 2954 + 4015 − 500
      );
      expect(find.text('Zaman'), findsOneWidget);
      // The distance stands on the map; when it does not fit there it is
      // in the bar label (A12.4b).
      final overlay = env.probe.lastConfig!.overlay;
      final inBar = find.textContaining(RegExp(r'^Yer · [0-9.]+ km$'));
      if (overlay.distanceLabel == null) {
        expect(inBar, findsOneWidget);
      } else {
        expect(inBar, findsNothing);
        expect(find.text('Yer'), findsOneWidget);
      }
      expect(find.text('2.954'), findsOneWidget);
      expect(find.text('4.015'), findsOneWidget);
      expect(find.byKey(const ValueKey('round-hint-penalty')), findsOneWidget);
      // The round box of the finished round is drawn as done; no time.
      expect(find.byKey(const ValueKey('time-chip')), findsNothing);
      expect(find.byKey(const ValueKey('fake-guess')), findsOneWidget);
      expect(find.byKey(const ValueKey('fake-correct')), findsOneWidget);
      expect(find.text('Sonraki tur'), findsOneWidget);
    });

    testWidgets('next round: the photo slides, no film holes (A12.3)', (
      tester,
    ) async {
      await openPlaying(tester, const Size(390, 844));
      await toResult(tester);
      await tester.pump(const Duration(seconds: 1));
      final maps = env.probe.instances;
      double x(String id) => tester
          .getTopLeft(
            find
                .descendant(
                  of: find.byKey(ValueKey('phone-frame-$id')),
                  matching: find.byType(RepaintBoundary),
                )
                .first,
          )
          .dx;
      final x0 = x('round-1');
      env.api.startRoundGate = Completer<void>();
      env.api.startRounds.add(
        makeStart(
          makeRound(id: 'round-9', number: 3),
          game: makeGame(total: 12600, played: 2),
        ),
      );
      await tester.tap(find.text('Sonraki tur'));
      await tester.pump();
      expect(env.api.calls.where((c) => c == 'startRound').length, 2);
      for (var i = 0; i < 25; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(x('round-1'), lessThan(x0));
      expect(find.byKey(const ValueKey('phone-frame-dark')), findsOneWidget);
      expect(find.byKey(const ValueKey('film-frame')), findsNothing);

      env.api.startRoundGate!.complete();
      for (var i = 0; i < 70; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(find.byKey(const ValueKey('phone-frame-round-9')), findsOneWidget);
      expect(find.byKey(const ValueKey('phone-frame-round-1')), findsNothing);
      expect(find.text('Tahmin et'), findsOneWidget);
      // The phone builds the map of a new round anew (one at a time).
      expect(env.probe.instances, maps + 1);
      expect(
        find.byKey(const ValueKey('fake-map'), skipOffstage: false),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('no hint opened: no bulb, no penalty row', (tester) async {
      await openPlaying(tester, const Size(390, 844));
      await toResult(tester);
      expect(find.bySemanticsLabel(RegExp('^İpuçları')), findsNothing);
      expect(find.byKey(const ValueKey('round-hint-penalty')), findsNothing);
    });

    testWidgets('time-up round without an answer shows the fallback', (
      tester,
    ) async {
      await openPlaying(tester, const Size(390, 844));
      env.api.guessResults.add(const RoundClosed());
      env.api.startRounds.add(
        makeStart(
          makeRound(id: 'round-2', number: 3),
          game: makeGame(total: 6969, played: 2),
        ),
      );
      await tester.tap(find.text('Nerede?'));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('fake-map')));
      await settle(tester);
      await tester.tap(find.text('Tahmin et'));
      await openSheet(tester);
      expect(find.text('Süre doldu'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('leaving and coming back', () {
    testWidgets('browser back and forward return to the same round', (
      tester,
    ) async {
      // One start_round only: the controller outlives the page, so coming
      // back shows the same round (year, pin and hints included) without a
      // second request; the server clock keeps running meanwhile.
      env.api.startRounds.add(
        makeStart(
          makeRound(number: 2, hints: [hintCard(1)]),
          game: makeGame(played: 1),
        ),
      );
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final navKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        env.appWith(
          home: Navigator(
            key: navKey,
            onGenerateRoute: (settings) => MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => settings.name == '/'
                  ? const Scaffold(body: Text('setup page'))
                  : const GuessScreen(gameId: 'g1'),
            ),
          ),
        ),
      );
      navKey.currentState!.pushNamed('/game');
      await openSheet(tester);
      expect(find.bySemanticsLabel('Tur 2 / 5'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('10 yıl geri'));
      await settle(tester);
      expect(flapText(tester, 'phone-year-flaps'), '1890');

      navKey.currentState!.pop(); // browser back
      await openSheet(tester);
      expect(find.text('setup page'), findsOneWidget);
      navKey.currentState!.pushNamed('/game'); // browser forward
      await openSheet(tester);

      expect(find.bySemanticsLabel('Tur 2 / 5'), findsOneWidget);
      expect(flapText(tester, 'phone-year-flaps'), '1890');
      expect(find.bySemanticsLabel(RegExp('^İpuçları')), findsOneWidget);
      expect(env.api.calls.where((c) => c == 'startRound').length, 1);
    });
  });

  group('safe insets scope', () {
    testWidgets('merges device insets into MediaQuery', (tester) async {
      late EdgeInsets seen;
      await tester.pumpWidget(
        MaterialApp(
          home: SafeInsetsScope(
            reader: () => const EdgeInsets.fromLTRB(0, 47, 0, 34),
            child: Builder(
              builder: (context) {
                seen = MediaQuery.paddingOf(context);
                return const SizedBox();
              },
            ),
          ),
        ),
      );
      expect(seen, const EdgeInsets.fromLTRB(0, 47, 0, 34));
    });
  });
}
