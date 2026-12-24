import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:histoguessr/core/api/models/game_models.dart';
import 'package:histoguessr/core/widgets/tour_help_button.dart';
import 'package:histoguessr/features/onboarding/onboarding_steps.dart';
import 'package:histoguessr/features/onboarding/onboarding_storage.dart';

import '../../helpers/fake_game_api.dart';
import '../../helpers/golden_helpers.dart' show loadGoldenFonts;
import '../guess/guess_test_app.dart';

/// First-game tour (A11.0b).
void main() {
  setUpAll(loadGoldenFonts);

  late FakeOnboardingStorage storage;
  late GuessTestEnv env;

  setUp(() {
    storage = FakeOnboardingStorage(seen: false);
    env = GuessTestEnv(onboarding: storage);
  });

  void queueRound({DateTime? deadline, bool daily = false}) {
    if (daily) {
      env.api.meta = const GameMeta(
        isDaily: true,
        dailyDate: '2026-11-17',
        regionId: null,
      );
    }
    env.api.startRounds.add(
      makeStart(
        makeRound(deadline: deadline, hintsAvailable: daily ? 0 : 3),
        game: makeGame(),
      ),
    );
  }

  Finder next() => find.byKey(const ValueKey('tour-next'));
  Finder back() => find.byKey(const ValueKey('tour-back'));
  Finder skip() => find.byKey(const ValueKey('tour-skip'));
  Finder card() => find.byKey(const ValueKey('tour-card'));
  Finder helpButton() => find.byType(TourHelpButton);
  Finder dot() => find.byKey(const ValueKey('tour-help-dot'));

  Future<void> frames(WidgetTester tester, [int n = 4]) async {
    for (var i = 0; i < n; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  group('saved flag', () {
    test('first read is false, then true after markSeen', () async {
      SharedPreferences.setMockInitialValues({});
      const store = SharedPrefsOnboardingStorage();
      expect(await store.isSeen(), isFalse);
      await store.markSeen();
      expect(await store.isSeen(), isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('histoguessr.onboarding_tour.v1'), isTrue);
    });

    test('a wrong stored type does not crash: counts as seen', () async {
      SharedPreferences.setMockInitialValues({
        'histoguessr.onboarding_tour.v1': 'junk',
      });
      expect(await const SharedPrefsOnboardingStorage().isSeen(), isTrue);
    });
  });

  group('target rectangles', () {
    testWidgets('visible, hidden by Offstage, and missing keys', (
      tester,
    ) async {
      final shown = GlobalKey();
      final hidden = GlobalKey();
      final loose = GlobalKey();
      final root = GlobalKey();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox.expand(
            key: root,
            child: Stack(
              children: [
                Positioned(
                  left: 10,
                  top: 20,
                  child: SizedBox(key: shown, width: 50, height: 30),
                ),
                Offstage(child: SizedBox(key: hidden, width: 50, height: 30)),
                Offstage(offstage: false, child: const SizedBox()),
              ],
            ),
          ),
        ),
      );
      final box = tester.renderObject<RenderBox>(find.byKey(root));
      expect(tourTargetRect(shown, box), const Rect.fromLTWH(10, 20, 50, 30));
      expect(tourTargetRect(hidden, box), isNull);
      expect(tourTargetRect(loose, box), isNull);
    });
  });

  group('automatic opening', () {
    testWidgets('opens on the first untimed round, step 1 of 4', (
      tester,
    ) async {
      queueRound();
      await env.pump(tester);
      await frames(tester);
      expect(card(), findsOneWidget);
      expect(find.text('Adım 1/4'), findsOneWidget);
      expect(find.text('Fotoğrafa iyi bak'), findsOneWidget);
      expect(back(), findsNothing); // no Back on the first step
      expect(skip(), findsOneWidget);
      expect(find.text('İleri'), findsOneWidget);
      // Nothing written until the player closes it.
      expect(storage.writes, 0);
    });

    testWidgets('does not open when it was seen', (tester) async {
      storage.seen = true;
      queueRound();
      await env.pump(tester);
      await frames(tester);
      expect(card(), findsNothing);
      expect(dot(), findsNothing);
    });

    testWidgets('a timed round (Daily too) does not open it and does not write '
        'the flag; the help button pulses', (tester) async {
      queueRound(deadline: t0.add(const Duration(seconds: 120)), daily: true);
      await env.pump(tester);
      await frames(tester);
      expect(card(), findsNothing);
      expect(storage.writes, 0);
      expect(storage.seen, isFalse);
      expect(dot(), findsOneWidget);
    });

    testWidgets('reduced motion: the dot is still, no running animation', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      queueRound(deadline: t0.add(const Duration(seconds: 120)));
      await env.pump(tester);
      expect(dot(), findsOneWidget);
      // Settles at once: nothing keeps animating.
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
    });

    testWidgets('the pulse stops by itself (no endless animation)', (
      tester,
    ) async {
      queueRound(deadline: t0.add(const Duration(seconds: 120)));
      await env.pump(tester);
      await tester.pump(const Duration(seconds: 5));
      expect(dot(), findsOneWidget); // still dot remains
    });
  });

  group('closing', () {
    testWidgets('Skip writes the flag and hides it', (tester) async {
      queueRound();
      await env.pump(tester);
      await frames(tester);
      await tester.tap(skip());
      await frames(tester);
      expect(card(), findsNothing);
      expect(storage.seen, isTrue);
      expect(storage.writes, 1);
      expect(dot(), findsNothing);
    });

    testWidgets('Next x3 then Start writes the flag', (tester) async {
      queueRound();
      await env.pump(tester);
      await frames(tester);
      for (var i = 2; i <= 4; i++) {
        await tester.tap(next());
        await frames(tester);
        expect(find.text('Adım $i/4'), findsOneWidget);
        expect(back(), findsOneWidget);
      }
      expect(find.text('Başla'), findsOneWidget);
      expect(find.text('İleri'), findsNothing);
      await tester.tap(next());
      await frames(tester);
      expect(card(), findsNothing);
      expect(storage.writes, 1);
    });

    testWidgets('Back goes to the previous step', (tester) async {
      queueRound();
      await env.pump(tester);
      await frames(tester);
      await tester.tap(next());
      await frames(tester);
      await tester.tap(back());
      await frames(tester);
      expect(find.text('Adım 1/4'), findsOneWidget);
    });

    testWidgets('second visit: stays closed (new screen, flag set)', (
      tester,
    ) async {
      queueRound();
      await env.pump(tester);
      await frames(tester);
      await tester.tap(skip());
      await frames(tester);

      // A second game opened later.
      final env2 = GuessTestEnv(onboarding: storage);
      env2.api.startRounds.add(makeStart(makeRound(), game: makeGame()));
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(env2.app());
      await frames(tester, 8);
      expect(card(), findsNothing);
    });

    testWidgets('"How to play?" opens it again, also when seen', (
      tester,
    ) async {
      storage.seen = true;
      queueRound();
      await env.pump(tester);
      expect(card(), findsNothing);
      await tester.tap(helpButton());
      await frames(tester);
      expect(card(), findsOneWidget);
      expect(find.text('Adım 1/4'), findsOneWidget);
    });

    testWidgets('timed round: manual open + Skip writes the flag', (
      tester,
    ) async {
      queueRound(deadline: t0.add(const Duration(seconds: 120)));
      await env.pump(tester);
      await tester.tap(helpButton());
      await frames(tester);
      expect(card(), findsOneWidget);
      await tester.tap(skip());
      await frames(tester);
      expect(storage.seen, isTrue);
      expect(dot(), findsNothing);
    });
  });

  group('keyboard and focus', () {
    testWidgets('Enter / right arrow = next, left arrow = back, Esc = skip', (
      tester,
    ) async {
      queueRound();
      await env.pump(tester);
      await frames(tester);
      // Focus starts on the primary button.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await frames(tester);
      expect(find.text('Adım 2/4'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await frames(tester);
      expect(find.text('Adım 3/4'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await frames(tester);
      expect(find.text('Adım 2/4'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await frames(tester);
      expect(card(), findsNothing);
      expect(storage.seen, isTrue);
    });

    testWidgets('Tab never leaves the tour card', (tester) async {
      queueRound();
      await env.pump(tester);
      await frames(tester);
      final cardElement = card().evaluate().single;
      for (var i = 0; i < 8; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final focused = FocusManager.instance.primaryFocus!.context!;
        expect(_isInside(focused, cardElement), isTrue, reason: 'Tab $i');
      }
    });

    testWidgets('focus returns to the help button after closing', (
      tester,
    ) async {
      queueRound();
      await env.pump(tester);
      await frames(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await frames(tester);
      final focused = FocusManager.instance.primaryFocus!.context!;
      expect(_isInside(focused, helpButton().evaluate().single), isTrue);
    });

    testWidgets('semantics: step label "Adım 2/4: …"', (tester) async {
      final handle = tester.ensureSemantics();
      queueRound();
      await env.pump(tester);
      await frames(tester);
      await tester.tap(next());
      await frames(tester);
      expect(
        find.bySemanticsLabel(RegExp(r'^Adım 2/4: Yeri haritada işaretle')),
        findsOneWidget,
      );
      handle.dispose();
    });
  });

  group('the game is untouched', () {
    testWidgets('the tour does not call the server nor submit', (tester) async {
      queueRound();
      await env.pump(tester);
      await frames(tester);
      final before = List<String>.of(env.api.calls);
      await tester.tap(next());
      await frames(tester);
      await tester.tap(skip());
      await frames(tester);
      expect(env.api.calls, before);
      expect(env.api.submits, isEmpty);
    });

    testWidgets('timed round: the ticker keeps running while it is open; '
        'when time runs out the round submits and the tour closes', (
      tester,
    ) async {
      queueRound(deadline: t0.add(const Duration(seconds: 30)));
      await env.pump(tester);
      await tester.tap(helpButton());
      await frames(tester);
      expect(card(), findsOneWidget);
      expect(env.ticker.running, isTrue);
      expect(
        tester
            .widget<Text>(
              find.descendant(
                of: find.byKey(const ValueKey('time-chip')),
                matching: find.byType(Text),
              ),
            )
            .data,
        '0:30',
      );

      // The server's clock runs on: time is up, the controller submits.
      env.api.guessResults.add(makeResult(timedOut: true));
      env.clock.advance(const Duration(seconds: 31));
      env.ticker.tick();
      await frames(tester, 8);
      expect(env.api.submits.length, 1);
      expect(card(), findsNothing);
      expect(storage.seen, isTrue);
    });

    testWidgets('the layer swallows taps on the page behind it', (
      tester,
    ) async {
      queueRound();
      await env.pump(tester);
      await frames(tester);
      await tester.tap(
        find.byKey(const ValueKey('fake-map')),
        warnIfMissed: false,
      );
      await frames(tester);
      // No pin dropped: "Tahmin et" stays disabled.
      expect(isEnabled(tester, 'Tahmin et'), isFalse);
    });
  });

  group('targets and the middle card', () {
    testWidgets('desktop: each step spotlights a real widget', (tester) async {
      queueRound();
      await env.pump(tester, size: const Size(1440, 900));
      await frames(tester);
      final overlay = tester.renderObject<RenderBox>(
        find.byKey(const ValueKey('tour-card')),
      );
      expect(overlay.size.width, lessThanOrEqualTo(360));
      for (var i = 0; i < 3; i++) {
        await tester.tap(next());
        await frames(tester);
        expect(tester.takeException(), isNull);
      }
    });

    for (final size in const [
      Size(1440, 900),
      Size(1024, 768),
      Size(900, 500),
    ]) {
      testWidgets('desktop ${size.width.toInt()}x${size.height.toInt()}: '
          'the card never covers the step target', (tester) async {
        queueRound();
        await env.pump(tester, size: size);
        await frames(tester);
        const targets = [
          ValueKey('where-card'),
          ValueKey('year-card'),
          ValueKey('dock-submit'),
        ];
        for (final key in targets) {
          await tester.tap(next());
          await frames(tester);
          final cardBox = tester.getRect(card());
          final target = tester.getRect(find.byKey(key));
          expect(
            cardBox.overlaps(target),
            isFalse,
            reason: '$key at $size: $cardBox vs $target',
          );
          expect(cardBox.left, greaterThanOrEqualTo(0));
          expect(cardBox.bottom, lessThanOrEqualTo(size.height));
        }
      });
    }

    for (final size in const [Size(390, 844), Size(360, 640)]) {
      testWidgets('phone ${size.width.toInt()}x${size.height.toInt()}: step 2 '
          'spotlights the "Nerede?" tab', (tester) async {
        queueRound();
        await env.pump(tester, size: size);
        await frames(tester);
        await tester.tap(next()); // step 2: map
        await frames(tester);
        expect(find.text('Adım 2/4'), findsOneWidget);
        final cardBox = tester.getRect(card());
        final tab = tester.getRect(find.byKey(const ValueKey('phone-tab-1')));
        expect(cardBox.overlaps(tab), isFalse);
        expect(
          (cardBox.center - size.center(Offset.zero)).distance,
          greaterThan(2),
          reason: 'not the centred (no target) card',
        );
        // No tab switch behind the tour.
        expect(find.byKey(const ValueKey('phone-year-flaps')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('mobile: year step spotlights the year card (tab is open)', (
      tester,
    ) async {
      queueRound();
      await env.pump(tester, size: const Size(390, 844));
      await frames(tester);
      await tester.tap(next());
      await frames(tester);
      await tester.tap(next()); // step 3: year
      await frames(tester);
      final cardBox = tester.getRect(card());
      // Not centred: the card sits next to the highlighted year card.
      expect(
        (cardBox.center - const Offset(195, 422)).distance,
        greaterThan(2),
      );
    });
  });

  group('card placement (pure)', () {
    const view = Size(400, 800);
    const card = Size(300, 150);

    test('no target = centred', () {
      final o = tourCardOffset(viewport: view, card: card, target: null);
      expect(o, const Offset(50, 325));
    });

    test('below the target when it fits', () {
      final o = tourCardOffset(
        viewport: view,
        card: card,
        target: const Rect.fromLTWH(20, 100, 200, 100),
      );
      expect(o.dy, 216);
      expect(o.dx, greaterThanOrEqualTo(16));
    });

    test('above the target when there is no room below', () {
      final o = tourCardOffset(
        viewport: view,
        card: card,
        target: const Rect.fromLTWH(20, 600, 200, 150),
      );
      expect(o.dy, 600 - 16 - 150);
    });

    test('beside the target when neither below nor above fits (A12.2)', () {
      const wide = Size(1440, 900);
      const right = Rect.fromLTWH(100, 100, 400, 700);
      final o = tourCardOffset(viewport: wide, card: card, target: right);
      expect(o.dx, 500 + 16);
      final c = Offset(o.dx, o.dy) & card;
      expect(c.overlaps(right), isFalse);
      const left = Rect.fromLTWH(1000, 100, 400, 700);
      final p = tourCardOffset(viewport: wide, card: card, target: left);
      expect((p & card).overlaps(left), isFalse);
      expect(p.dx, 1000 - 16 - 300);
    });

    test('full-width photo: card centred just above its bottom edge', () {
      const wide = Size(1440, 900);
      const photo = Rect.fromLTWH(0, 0, 1440, 728);
      final o = tourCardOffset(viewport: wide, card: card, target: photo);
      expect(o.dx, (1440 - 300) / 2);
      expect(o.dy + 150, 728 - 16);
    });

    test('big target = never outside the margins', () {
      final o = tourCardOffset(
        viewport: view,
        card: card,
        target: const Rect.fromLTWH(0, 0, 400, 800),
      );
      expect(o.dx, inInclusiveRange(16, 400 - 300 - 16));
      expect(o.dy, inInclusiveRange(16, 800 - 150 - 16));
    });
  });
}

bool _isInside(BuildContext inner, Element outer) {
  var found = false;
  inner.visitAncestorElements((e) {
    if (identical(e, outer)) {
      found = true;
      return false;
    }
    return true;
  });
  return found;
}
