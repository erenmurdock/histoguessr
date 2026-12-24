import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_sizes.dart';
import 'package:histoguessr/core/widgets/corner_map_card.dart';
import 'package:histoguessr/core/widgets/input_modality.dart';
import 'package:histoguessr/features/guess/desktop/desktop_metrics.dart';

import '../../helpers/fake_game_api.dart';
import 'guess_test_app.dart';

/// The desktop guess screen's corner map (A12.2): 316 px, 520 px while the
/// pointer is over it, 65 % of the photo area with the enlarge button.
const _card = ValueKey('corner-map-card');
const _enlarge = ValueKey('corner-map-enlarge');

void main() {
  late GuessTestEnv env;

  setUp(() {
    env = GuessTestEnv();
    InputModality.reset();
  });

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(1440, 900),
    int hints = 0,
  }) async {
    env.api.startRounds.add(
      makeStart(
        makeRound(hints: [for (var i = 1; i <= hints; i++) hintCard(i)]),
      ),
    );
    await env.pump(tester, size: size);
  }

  CornerMapState state(WidgetTester tester) =>
      tester.state<CornerMapCardState>(find.byType(CornerMapCard)).state;

  double width(WidgetTester tester) => tester.getSize(find.byKey(_card)).width;

  /// Resize animation (280 ms) plus a frame.
  Future<void> resize(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(
      AppSizes.cornerMapResize + const Duration(milliseconds: 20),
    );
  }

  testWidgets('opens at 316 px; the opening camera move does not grow it', (
    tester,
  ) async {
    await open(tester);
    await resize(tester);
    expect(state(tester), CornerMapState.base);
    expect(width(tester), closeTo(AppSizes.cornerMapBaseWidth, 0.5));
    // A programmatic camera move (fit to the region) never grows the card.
    env.probe.userCameraMove();
    await resize(tester);
    expect(state(tester), CornerMapState.base);
  });

  testWidgets('a new round opens at 316 px too', (tester) async {
    await open(tester);
    env.probe.userPointerMove();
    await resize(tester);
    expect(state(tester), CornerMapState.hover);
    await tester.tap(find.byKey(const ValueKey('fake-map')));
    await tester.pump(const Duration(milliseconds: 10));
    env.api.guessResults.add(makeResult());
    await tester.tap(find.byKey(const ValueKey('dock-submit')));
    await resize(tester);
    await tester.pump(const Duration(seconds: 2));
    env.api.startRounds.add(
      makeStart(
        makeRound(id: 'round-2', number: 2),
        game: makeGame(total: 7000, played: 1),
      ),
    );
    await tester.tap(buttonLabeled('Sonraki tur'));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    await resize(tester);
    expect(state(tester), CornerMapState.base);
    expect(width(tester), closeTo(AppSizes.cornerMapBaseWidth, 0.5));
  });

  testWidgets('the map\'s own mouse move grows the card to 520 px', (
    tester,
  ) async {
    await open(tester);
    env.probe.userPointerMove();
    await resize(tester);
    expect(state(tester), CornerMapState.hover);
    expect(width(tester), closeTo(AppSizes.cornerMapHoverWidth, 0.5));
  });

  testWidgets('hover: grows on enter, shrinks 400 ms after leaving', (
    tester,
  ) async {
    await open(tester);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.byKey(_card)));
    await resize(tester);
    expect(state(tester), CornerMapState.hover);

    await mouse.moveTo(const Offset(300, 300));
    await tester.pump(const Duration(milliseconds: 390));
    expect(state(tester), CornerMapState.hover, reason: 'not before 400 ms');
    await tester.pump(const Duration(milliseconds: 20));
    expect(state(tester), CornerMapState.base);
    await resize(tester);
    expect(width(tester), closeTo(AppSizes.cornerMapBaseWidth, 0.5));
  });

  testWidgets('dragging the map (camera moves) delays the shrink', (
    tester,
  ) async {
    await open(tester);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.byKey(_card)));
    await resize(tester);
    await mouse.moveTo(const Offset(300, 300));
    await tester.pump(const Duration(milliseconds: 300));
    env.probe.userCameraMove(); // still panning: the timer starts again
    await tester.pump(const Duration(milliseconds: 300));
    expect(state(tester), CornerMapState.hover);
    await tester.pump(const Duration(milliseconds: 120));
    expect(state(tester), CornerMapState.base);
  });

  testWidgets('enlarge: 65 % of the photo area; again or Esc shrinks', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.byKey(_enlarge));
    await resize(tester);
    expect(state(tester), CornerMapState.enlarged);
    const area = Size(1440, 900 - AppSizes.dockHeight);
    final card = tester.getRect(find.byKey(_card));
    expect(card.width, closeTo(area.width * 0.65, 0.5));
    expect(card.height, closeTo(area.height * 0.65, 0.5));
    // Under the top boxes and above the dock.
    expect(card.top, greaterThanOrEqualTo(DesktopGuessMetrics.overlayBottom));
    expect(card.bottom, lessThanOrEqualTo(area.height));

    await tester.tap(find.byKey(_enlarge));
    await resize(tester);
    expect(state(tester), isNot(CornerMapState.enlarged));

    await tester.tap(find.byKey(_enlarge));
    await resize(tester);
    expect(state(tester), CornerMapState.enlarged);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await resize(tester);
    expect(state(tester), isNot(CornerMapState.enlarged));
  });

  for (final size in const [Size(900, 500), Size(1366, 650)]) {
    testWidgets('${size.width.toInt()}x${size.height.toInt()}: 520 and 65 % '
        'stay under the top boxes', (tester) async {
      await open(tester, size: size, hints: 2);
      final area = DesktopGuessMetrics.of(size).photoArea;
      env.probe.userPointerMove();
      await resize(tester);
      var card = tester.getRect(find.byKey(_card));
      expect(card.top, greaterThanOrEqualTo(DesktopGuessMetrics.overlayBottom));
      expect(card.bottom, lessThanOrEqualTo(area.height));
      await tester.tap(find.byKey(_enlarge));
      await resize(tester);
      card = tester.getRect(find.byKey(_card));
      expect(card.top, greaterThanOrEqualTo(DesktopGuessMetrics.overlayBottom));
      expect(card.bottom, lessThanOrEqualTo(area.height));
      expect(tester.takeException(), isNull);
      // Over the hints panel the map stays on top.
      final hints = tester.getRect(find.byKey(const ValueKey('hints-panel')));
      final overlap = hints.intersect(card);
      if (overlap.width > 0 && overlap.height > 0) {
        final result = HitTestResult();
        tester.binding.hitTestInView(
          result,
          overlap.center,
          tester.view.viewId,
        );
        final map = tester.renderObject(find.byKey(const ValueKey('fake-map')));
        expect(result.path.any((e) => e.target == map), isTrue);
      }
    });
  }

  testWidgets('one map instance; it is laid out at two sizes only', (
    tester,
  ) async {
    await open(tester);
    final before = tester.element(find.byKey(const ValueKey('fake-map')));
    env.probe.sizes.clear();
    env.probe.userPointerMove();
    // Every frame of the grow animation.
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.tap(find.byKey(_enlarge));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(env.probe.sizes, hasLength(2), reason: '520 then 65 %');
    expect(env.probe.instances, 1);
    expect(
      identical(tester.element(find.byKey(const ValueKey('fake-map'))), before),
      isTrue,
    );
  });

  testWidgets('pure size rule: limits bound every state', (tester) async {
    const area = Size(900, 328);
    final limit = DesktopGuessMetrics.cornerMapLimit(area);
    for (final s in CornerMapState.values) {
      final size = cornerMapCardSize(s, area, limit);
      expect(size.width, lessThanOrEqualTo(limit.width + 0.01));
      expect(size.height, lessThanOrEqualTo(limit.height + 0.01));
    }
  });
}
