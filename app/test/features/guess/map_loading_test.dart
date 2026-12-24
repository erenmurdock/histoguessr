import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/models/round_models.dart';
import 'package:histoguessr/core/map/guess_map.dart';
import 'package:histoguessr/core/theme/app_motion.dart';
import 'package:histoguessr/core/widgets/app_icon_button.dart';
import 'package:histoguessr/core/widgets/where_map_box.dart';
import 'package:histoguessr/features/guess/guess_controller.dart';
import 'package:histoguessr/features/guess/guess_screen.dart';
import 'package:histoguessr/features/guess/guess_state.dart';

import '../../helpers/fake_game_api.dart';
import '../../helpers/fake_guess_map.dart';
import 'guess_test_app.dart';

/// A12.3: the map until its style is loaded (opaque "loading" cover, no
/// pin, one automatic rebuild, "could not be loaded" + "Try again"), the
/// new-round cover that waits for the map, and the small result map
/// without +/-.

const _loading = ValueKey('map-loading');
const _failed = ValueKey('map-load-failed');
const _retry = ValueKey('map-retry');

GuessState _state(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(GuessScreen)))
        .read(guessControllerProvider('g1'));

Future<void> _frames(WidgetTester tester, Duration total) async {
  const step = Duration(milliseconds: 16);
  var left = total;
  while (left > Duration.zero) {
    final d = left < step ? left : step;
    await tester.pump(d);
    left -= d;
  }
}

void main() {
  late GuessTestEnv env;
  setUp(() {
    env = GuessTestEnv();
    env.probe.ready = FakeMapReady.manual;
  });

  Future<void> open(WidgetTester tester, {RoundView? round}) async {
    env.api.startRounds.add(
      makeStart(round ?? makeRound(), game: makeGame(total: 0, played: 0)),
    );
    await env.pump(tester, size: const Size(1440, 900));
  }

  group('map loading (A12.3)', () {
    testWidgets('opaque cover until ready, no pin meanwhile, then normal', (
      tester,
    ) async {
      await open(tester);
      expect(find.byKey(_loading), findsOneWidget);
      expect(find.text('Harita yükleniyor'), findsOneWidget);
      final cover = tester.widget<ColoredBox>(find.byKey(_loading));
      expect(cover.color.a, 1, reason: 'the cover is opaque');

      // A tap on the not-ready map places no pin.
      await tester.tap(find.byKey(_loading), warnIfMissed: false);
      await tester.pump();
      expect(_state(tester).pin, isNull);
      // Neither does Enter / Space on the focused map.
      expect(env.probe.instances, 1);

      env.probe.makeReady();
      await tester.pump();
      await tester.pump();
      expect(find.byKey(_loading), findsNothing);
      await tester.tap(find.byKey(const ValueKey('fake-map')));
      await tester.pump(const Duration(milliseconds: 10));
      expect(_state(tester).pin, isNotNull);
    });

    testWidgets('a map that is ready at once never shows the cover', (
      tester,
    ) async {
      env.probe.ready = FakeMapReady.immediate;
      await open(tester);
      expect(find.byKey(_loading), findsNothing);
      await tester.pump(WhereMapBox.loadTimeout * 3);
      expect(env.probe.instances, 1);
    });

    testWidgets('never ready: one rebuild, then failed + retry', (
      tester,
    ) async {
      await open(tester);
      expect(env.probe.instances, 1);

      await tester.pump(WhereMapBox.loadTimeout);
      await tester.pump();
      // Built again once by itself, still loading.
      expect(env.probe.instances, 2);
      expect(find.byKey(_loading), findsOneWidget);
      expect(find.byKey(_failed), findsNothing);

      await tester.pump(WhereMapBox.loadTimeout);
      await tester.pump();
      expect(env.probe.instances, 2, reason: 'no second automatic rebuild');
      expect(find.byKey(_failed), findsOneWidget);
      expect(find.text('Harita yüklenemedi'), findsOneWidget);
      expect(find.byKey(_retry), findsOneWidget);

      await tester.tap(find.byKey(_retry));
      await tester.pump();
      expect(env.probe.instances, 3);
      expect(find.byKey(_loading), findsOneWidget);

      env.probe.makeReady();
      await tester.pump();
      await tester.pump();
      expect(find.byKey(_loading), findsNothing);
      expect(find.byKey(_failed), findsNothing);
      await tester.tap(find.byKey(const ValueKey('fake-map')));
      await tester.pump(const Duration(milliseconds: 10));
      expect(_state(tester).pin, isNotNull);
    });

    testWidgets('late map: year and hints kept, the map then works', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(buttonLabeled('+10'));
      await tester.pump();
      final year = _state(tester).year;
      expect(year, isNot(1900));
      env.api.reveals.add(
        HintReveal(roundId: 'round-1', hintsRevealed: 1, hint: hintCard(1)),
      );
      await tester.tap(find.byKey(const ValueKey('dock-hint')));
      await tester.pump(const Duration(milliseconds: 10));
      await tester.pump(const Duration(milliseconds: 300));
      expect(_state(tester).hints, hasLength(1));

      // The first map never comes; the rebuilt one does.
      await tester.pump(WhereMapBox.loadTimeout);
      await tester.pump();
      env.probe.makeReady();
      await tester.pump();
      await tester.pump();
      expect(find.byKey(_loading), findsNothing);
      expect(_state(tester).year, year);
      expect(_state(tester).hints, hasLength(1));
      await tester.tap(find.byKey(const ValueKey('fake-map')));
      await tester.pump(const Duration(milliseconds: 10));
      expect(_state(tester).pin, isNotNull);
      expect(_state(tester).year, year);
    });

    testWidgets('timed round: the countdown and the time-out still run', (
      tester,
    ) async {
      await open(
        tester,
        round: makeRound(deadline: t0.add(const Duration(seconds: 30))),
      );
      expect(find.byKey(_loading), findsOneWidget);
      expect(env.ticker.running, isTrue);

      env.api.guessResults.add(makeResult(timedOut: true));
      env.clock.advance(const Duration(seconds: 31));
      env.ticker.tick();
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      // The empty "time is up" notice went out, no pin was ever possible.
      expect(env.api.submits, hasLength(1));
      expect(env.api.submits.single.point, isNull);
      expect(_state(tester).phase, GuessPhase.result);
    });
  });

  group('new-round map cover waits for the map (A12.3)', () {
    Future<void> toRound2(WidgetTester tester) async {
      env.probe.ready = FakeMapReady.immediate;
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('fake-map')));
      await tester.pump(const Duration(milliseconds: 10));
      env.api.guessResults.add(makeResult(guessYear: 1850));
      await tester.tap(buttonLabeled('Tahmin et'));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      await _frames(tester, const Duration(milliseconds: 2800));
      env.api.startRounds.add(
        makeStart(
          makeRound(id: 'round-2', number: 2),
          game: makeGame(total: 7000, played: 1),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('next-round')));
      await tester.pump();
      await tester.pump();
      expect(_state(tester).round!.roundId, 'round-2');
    }

    double coverOpacity(WidgetTester tester) => tester
        .widget<FadeTransition>(
          find
              .ancestor(
                of: find.byKey(const ValueKey('map-cover')),
                matching: find.byType(FadeTransition),
              )
              .first,
        )
        .opacity
        .value;

    testWidgets('stays opaque while the map still clears, then fades', (
      tester,
    ) async {
      env.probe.settleGate = Completer<void>();
      await toRound2(tester);
      expect(find.byKey(const ValueKey('map-cover-round-2')), findsOneWidget);
      await _frames(tester, const Duration(milliseconds: 300));
      expect(env.probe.settleCalls, greaterThan(0));
      expect(coverOpacity(tester), 1, reason: 'old drawings still there');

      env.probe.settleGate!.complete();
      await tester.pump();
      await _frames(tester, AppMotion.mapCover + AppMotion.mapCover);
      expect(coverOpacity(tester), 0);
    });

    testWidgets('a map that never settles: the cover goes after the cap', (
      tester,
    ) async {
      env.probe.settleGate = Completer<void>();
      await toRound2(tester);
      await _frames(tester, const Duration(milliseconds: 500));
      expect(coverOpacity(tester), 1);
      await _frames(tester, const Duration(milliseconds: 200));
      await _frames(tester, AppMotion.mapCover + AppMotion.mapCover);
      expect(coverOpacity(tester), 0);
    });

    testWidgets('reduced motion: the cover still waits for the map', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      env.probe.settleGate = Completer<void>();
      await toRound2(tester);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const ValueKey('map-cover-round-2')), findsOneWidget);
      expect(coverOpacity(tester), 1);
      env.probe.settleGate!.complete();
      await tester.pump();
      await tester.pump();
      expect(coverOpacity(tester), 0);
    });
  });

  group('small result map without +/- (A12.3)', () {
    testWidgets('no zoom column on the small map, back when enlarged', (
      tester,
    ) async {
      env.probe.ready = FakeMapReady.immediate;
      await open(tester);
      final zoomIn = find.byWidgetPredicate(
        (w) => w is AppIconButton && w.semanticLabel == 'Yakınlaştır',
      );
      expect(zoomIn, findsOneWidget, reason: 'while guessing');

      await tester.tap(find.byKey(const ValueKey('fake-map')));
      await tester.pump(const Duration(milliseconds: 10));
      env.api.guessResults.add(makeResult(guessYear: 1850));
      await tester.tap(buttonLabeled('Tahmin et'));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      await _frames(tester, const Duration(milliseconds: 2800));
      expect(zoomIn, findsNothing);
      expect(find.byKey(const ValueKey('map-enlarge')), findsOneWidget);
      expect(
        env.probe.lastConfig!.captionReserve!.topRight,
        Size.zero,
        reason: 'the camera does not keep room for a missing column',
      );

      await tester.tap(find.byKey(const ValueKey('map-enlarge')));
      await _frames(tester, const Duration(milliseconds: 600));
      expect(zoomIn, findsOneWidget);
      expect(env.probe.lastConfig!.captionReserve!.topRight, isNot(Size.zero));
    });
  });

  test('controller readiness follows the attached map', () {
    final c = GuessMapController();
    final a = FakeMapProbe();
    final b = FakeMapProbe();
    c.attach(a);
    expect(c.ready.value, isFalse);
    c.reportReady(b);
    expect(c.ready.value, isFalse, reason: 'not the attached map');
    c.reportReady(a);
    expect(c.ready.value, isTrue);
    c.attach(b);
    expect(c.ready.value, isFalse, reason: 'a new map starts over');
    c.detach(a);
    c.reportReady(b);
    expect(c.ready.value, isTrue);
    c.detach(b);
    expect(c.ready.value, isFalse);
  });
}
