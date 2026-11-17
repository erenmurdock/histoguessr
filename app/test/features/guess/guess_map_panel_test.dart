import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/widgets/app_header.dart';
import 'package:histoguessr/core/widgets/app_icon_button.dart';
import 'package:histoguessr/core/widgets/where_card.dart';
import 'package:histoguessr/core/widgets/zoomable_photo.dart';

import '../../helpers/fake_game_api.dart';
import '../../helpers/golden_helpers.dart' show loadGoldenFonts;
import 'guess_test_app.dart';

const _panel = ValueKey('map-panel');
const _larger = ValueKey('map-panel-larger');
const _smaller = ValueKey('map-panel-smaller');
const _close = ValueKey('map-panel-close');

Finder _iconButton(String label) => find.byWidgetPredicate(
  (w) => w is AppIconButton && w.semanticLabel == label,
  description: 'AppIconButton "$label"',
);

Finder get _expand => _iconButton('Haritayı büyüt');

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late GuessTestEnv env;

  setUp(() => env = GuessTestEnv());

  Future<void> openPlaying(
    WidgetTester tester, {
    Size size = const Size(1440, 1000),
    DateTime? deadline,
  }) async {
    env.api.startRounds.add(makeStart(makeRound(deadline: deadline)));
    await env.pump(tester, size: size);
  }

  Future<void> openPanel(WidgetTester tester) async {
    await tester.tap(_expand);
    await _settle(tester);
  }

  double photoWidth(WidgetTester tester) =>
      tester.getSize(find.byType(ZoomablePhoto)).width;

  double panelFraction(WidgetTester tester) =>
      tester.getSize(find.byKey(_panel)).width / photoWidth(tester);

  bool enabled(WidgetTester tester, Key key) =>
      tester.widget<AppIconButton>(find.byKey(key)).onPressed != null;

  testWidgets('opens at 65 %, anchored to the photo bottom right corner', (
    tester,
  ) async {
    await openPlaying(tester);
    expect(find.byKey(_panel), findsNothing);
    expect(find.text('Harita büyütüldü'), findsNothing);

    await openPanel(tester);
    expect(find.byKey(_panel), findsOneWidget);
    expect(panelFraction(tester), closeTo(0.65, 0.005));
    // Height has the same fraction of the photo height.
    final photo = tester.getRect(find.byType(ZoomablePhoto));
    final panel = tester.getRect(find.byKey(_panel));
    expect(panel.height / photo.height, closeTo(0.65, 0.005));
    expect(photo.right - panel.right, 12);
    expect(photo.bottom - panel.bottom, 12);
    // The photo's top left stays visible.
    expect(panel.left, greaterThan(photo.left + 100));
    // The card shows the placeholder, and there is ONE map instance.
    expect(find.text('Harita büyütüldü'), findsOneWidget);
    expect(find.byKey(const ValueKey('fake-map')), findsOneWidget);
    expect(_expand, findsNothing); // the panel's map has no enlarge button
  });

  testWidgets('levels: larger / smaller, limits, remembered across reopen', (
    tester,
  ) async {
    await openPlaying(tester);
    await openPanel(tester);

    await tester.tap(find.byKey(_larger));
    await _settle(tester);
    expect(panelFraction(tester), closeTo(0.85, 0.005));
    expect(enabled(tester, _larger), isFalse);
    expect(enabled(tester, _smaller), isTrue);

    // Close and reopen: the level is remembered.
    await tester.tap(find.byKey(_close));
    await _settle(tester);
    expect(find.byKey(_panel), findsNothing);
    await openPanel(tester);
    expect(panelFraction(tester), closeTo(0.85, 0.005));

    await tester.tap(find.byKey(_smaller));
    await tester.tap(find.byKey(_smaller));
    await _settle(tester);
    expect(panelFraction(tester), closeTo(0.5, 0.005));
    expect(enabled(tester, _smaller), isFalse);
    expect(enabled(tester, _larger), isTrue);
  });

  testWidgets('reduce motion: size changes without animation', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await openPlaying(tester);
    await tester.tap(_expand);
    await tester.pump();
    await tester.tap(find.byKey(_larger));
    await tester.pump();
    expect(panelFraction(tester), closeTo(0.85, 0.005));
  });

  testWidgets('Esc closes; focus returns to "Enlarge map"', (tester) async {
    await openPlaying(tester);
    await openPanel(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await _settle(tester);

    expect(find.byKey(_panel), findsNothing);
    final focus = FocusManager.instance.primaryFocus;
    expect(
      focus?.context
          ?.findAncestorWidgetOfExactType<AppIconButton>()
          ?.semanticLabel,
      'Haritayı büyüt',
    );
  });

  testWidgets('the pin is one state: dropped in the panel, shown in the card', (
    tester,
  ) async {
    await openPlaying(tester);
    await openPanel(tester);
    await tester.tap(find.byKey(const ValueKey('fake-map')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('fake-guess')), findsOneWidget);

    await tester.tap(find.byKey(_close));
    await _settle(tester);
    expect(find.byKey(const ValueKey('fake-guess')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(WhereCard),
        matching: find.byKey(const ValueKey('fake-guess')),
      ),
      findsOneWidget,
    );
    expect(find.textContaining('41.05'), findsWidgets);
    expect(
      find.textContaining('iğne bırakılmadı', findRichText: true),
      findsNothing,
    );
  });

  testWidgets('the map State survives the move (single instance)', (
    tester,
  ) async {
    await openPlaying(tester);
    final fake = find.byWidgetPredicate(
      (w) => w.runtimeType.toString() == 'FakeGuessMap',
    );
    final before = tester.state(fake);
    await openPanel(tester);
    expect(identical(tester.state(fake), before), isTrue);
    await tester.tap(find.byKey(_close));
    await _settle(tester);
    expect(identical(tester.state(fake), before), isTrue);
  });

  testWidgets('year card, submit and clock stay usable while open', (
    tester,
  ) async {
    await openPlaying(tester, deadline: t0.add(const Duration(seconds: 84)));
    await openPanel(tester);
    expect(find.text('01:24'), findsOneWidget);
    expect(find.text('Ne zaman?'), findsOneWidget);
    expect(isEnabled(tester, 'Tahmini gönder'), isFalse);
    await tester.tap(find.byKey(const ValueKey('fake-map')));
    await _settle(tester);
    expect(isEnabled(tester, 'Tahmini gönder'), isTrue);
  });

  testWidgets(
    'submitting closes the panel; the result map has its own enlarge button',
    (tester) async {
      await openPlaying(tester);
      await openPanel(tester);
      await tester.tap(find.byKey(const ValueKey('fake-map')));
      await _settle(tester);

      env.api.guessResults.add(makeResult());
      await tester.tap(buttonLabeled('Tahmini gönder'));
      await _settle(tester);

      expect(find.byKey(const ValueKey('round-score')), findsOneWidget);
      expect(find.byKey(_panel), findsNothing);
      expect(_expand, findsOneWidget); // A5.4: the result map can be enlarged
    },
  );

  testWidgets('the countdown submitting automatically closes the panel', (
    tester,
  ) async {
    await openPlaying(tester, deadline: t0.add(const Duration(seconds: 84)));
    await openPanel(tester);
    await tester.tap(find.byKey(const ValueKey('fake-map')));
    await _settle(tester);
    expect(find.byKey(_panel), findsOneWidget);

    env.api.guessResults.add(makeResult());
    env.clock.advance(const Duration(seconds: 90));
    env.ticker.tick();
    await _settle(tester);

    expect(env.api.submits, hasLength(1));
    expect(find.byKey(_panel), findsNothing);
    expect(find.byKey(const ValueKey('round-score')), findsOneWidget);
    expect(_expand, findsOneWidget);
  });

  testWidgets('result map: enlarge opens the panel with the same result '
      'drawing; closing returns to the card', (tester) async {
    await openPlaying(tester);
    await tester.tap(find.byKey(const ValueKey('fake-map')));
    await _settle(tester);
    env.api.guessResults.add(makeResult());
    await tester.tap(buttonLabeled('Tahmini gönder'));
    await _settle(tester);
    await tester.pump(const Duration(seconds: 2));

    await tester.tap(_expand);
    await _settle(tester);
    expect(find.byKey(_panel), findsOneWidget);
    expect(
      find.byKey(const ValueKey('result-map-placeholder')),
      findsOneWidget,
    );
    final overlay = env.probe.lastConfig!.overlay;
    expect(overlay.isResult, isTrue);
    expect(overlay.linePath, isNotNull);
    expect(find.byKey(const ValueKey('fake-map')), findsOneWidget);

    await tester.tap(find.byKey(_close));
    await _settle(tester);
    expect(find.byKey(_panel), findsNothing);
    expect(find.byKey(const ValueKey('result-map-placeholder')), findsNothing);
    expect(find.byKey(const ValueKey('fake-map')), findsOneWidget);
  });

  testWidgets('photo zoom buttons move to the bottom left while open', (
    tester,
  ) async {
    await openPlaying(tester);
    Finder photoButtons() => find.descendant(
      of: find.byType(ZoomablePhoto),
      matching: find.byType(AppIconButton),
    );
    final photo = tester.getRect(find.byType(ZoomablePhoto));
    expect(
      tester.getCenter(photoButtons().first).dx,
      greaterThan(photo.center.dx),
    );

    await openPanel(tester);
    for (final e in photoButtons().evaluate()) {
      final c = tester.getCenter(find.byElementPredicate((x) => x == e));
      expect(c.dx, lessThan(photo.left + 80));
      expect(c.dy, greaterThan(photo.center.dy));
    }
  });

  group('narrow layout (< 900): full-screen map', () {
    setUpAll(loadGoldenFonts);

    testWidgets('fills the body, header with the clock stays visible', (
      tester,
    ) async {
      await openPlaying(
        tester,
        size: const Size(800, 900),
        deadline: t0.add(const Duration(seconds: 84)),
      );
      await tester.ensureVisible(_expand);
      await tester.pump();
      await tester.tap(_expand);
      await _settle(tester);

      expect(find.byKey(_panel), findsOneWidget);
      final header = tester.getRect(find.byType(AppHeader));
      final panel = tester.getRect(find.byKey(_panel));
      expect(panel.top, greaterThanOrEqualTo(header.bottom));
      expect(panel.bottom, closeTo(900 - 32, 1)); // page padding
      expect(panel.width, greaterThan(700));
      // Header content (clock, logo subtitle) is still there and on top.
      expect(find.text('01:24'), findsOneWidget);
      expect(find.text('Serbest oyun'), findsOneWidget);
      // Only the close button, no size buttons.
      expect(find.byKey(_close), findsOneWidget);
      expect(find.byKey(_larger), findsNothing);
      expect(find.byKey(_smaller), findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _settle(tester);
      expect(find.byKey(_panel), findsNothing);
      expect(find.byKey(const ValueKey('fake-map')), findsOneWidget);
    });

    testWidgets('close button closes it', (tester) async {
      await openPlaying(tester, size: const Size(600, 900));
      await tester.ensureVisible(_expand);
      await tester.pump();
      await tester.tap(_expand);
      await _settle(tester);
      await tester.tap(find.byKey(_close));
      await _settle(tester);
      expect(find.byKey(_panel), findsNothing);
    });
  });

  group('wide layout block', () {
    testWidgets('1920x900: photo and sidebar are adjacent (24) and centred', (
      tester,
    ) async {
      await openPlaying(tester, size: const Size(1920, 900));
      final photo = tester.getRect(find.byType(ZoomablePhoto));
      final card = tester.getRect(find.byType(WhereCard));
      expect(card.left - photo.right, closeTo(24, 0.5));
      expect(photo.left, closeTo(1920 - card.right, 1));
    });
  });
}
