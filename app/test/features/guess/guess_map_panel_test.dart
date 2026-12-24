import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/features/guess/desktop/desktop_metrics.dart';

import '../../helpers/fake_game_api.dart';
import 'guess_test_app.dart';

const _enlarged = ValueKey('enlarged-map');
const _button = ValueKey('map-enlarge');
const _placeholder = ValueKey('map-slot-placeholder');

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The enlarged map (A12.2): only the enlarge button opens it (no hover);
/// it grows to the left over the photo, up to 65 % of the photo; a second
/// press or Esc shrinks it back. One map instance all along.
void main() {
  late GuessTestEnv env;

  setUp(() => env = GuessTestEnv());

  Future<void> openPlaying(
    WidgetTester tester, {
    Size size = const Size(1440, 900),
  }) async {
    env.api.startRounds.add(makeStart(makeRound()));
    await env.pump(tester, size: size);
  }

  testWidgets('hovering the map does not enlarge it', (tester) async {
    await openPlaying(tester);
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    await gesture.moveTo(
      tester.getCenter(find.byKey(const ValueKey('fake-map'))),
    );
    await _settle(tester);
    expect(find.byKey(_enlarged), findsNothing);
  });

  for (final size in const [Size(1440, 900), Size(1024, 768), Size(900, 500)]) {
    testWidgets('enlarge -> 65 % of the photo, second press shrinks, '
        '${size.width.toInt()}x${size.height.toInt()}', (tester) async {
      await openPlaying(tester, size: size);
      final small = tester.getSize(find.byKey(const ValueKey('fake-map')));
      await tester.tap(find.byKey(_button));
      await _settle(tester);
      expect(find.byKey(_enlarged), findsOneWidget);
      expect(find.byKey(_placeholder), findsOneWidget);
      expect(find.byKey(const ValueKey('fake-map')), findsOneWidget);
      final rect = DesktopGuessMetrics.of(size).enlargedMapRect;
      final frame = tester.getRect(find.byKey(_enlarged));
      expect(frame.left, closeTo(rect.left, 1));
      expect(frame.width, closeTo(rect.width, 1));
      expect(frame.height, closeTo(rect.height, 1));
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(_button));
      await _settle(tester);
      expect(find.byKey(_enlarged), findsNothing);
      expect(find.byKey(_placeholder), findsNothing);
      expect(
        tester.getSize(find.byKey(const ValueKey('fake-map'))),
        small,
        reason: 'the map is back in its slot',
      );
    });
  }

  testWidgets('Esc shrinks the map; the focus goes back to the button', (
    tester,
  ) async {
    await openPlaying(tester);
    await tester.tap(find.byKey(_button));
    await _settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await _settle(tester);
    expect(find.byKey(_enlarged), findsNothing);
    final focused = FocusManager.instance.primaryFocus?.context;
    expect(focused, isNotNull);
    var onButton = false;
    focused!.visitAncestorElements((e) {
      if (e.widget.key == _button) onButton = true;
      return !onButton;
    });
    expect(
      onButton || focused.widget.key == _button,
      isTrue,
      reason: 'focus returns to the enlarge button',
    );
  });

  testWidgets('the map resizes only twice per open/close (fixed size while '
      'the frame animates)', (tester) async {
    await openPlaying(tester);
    final sizes = <Size>{};
    sizes.add(tester.getSize(find.byKey(const ValueKey('fake-map'))));
    await tester.tap(find.byKey(_button));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      sizes.add(tester.getSize(find.byKey(const ValueKey('fake-map'))));
    }
    await tester.tap(find.byKey(_button));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      sizes.add(tester.getSize(find.byKey(const ValueKey('fake-map'))));
    }
    expect(sizes, hasLength(2), reason: 'slot size and enlarged size only');
  });

  testWidgets('submit closes the enlarged map; the result map enlarges too', (
    tester,
  ) async {
    await openPlaying(tester);
    await tester.tap(find.byKey(const ValueKey('fake-map')));
    await _settle(tester);
    await tester.tap(find.byKey(_button));
    await _settle(tester);
    env.api.guessResults.add(makeResult());
    await tester.tap(buttonLabeled('Tahmin et'));
    await _settle(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(find.byKey(_enlarged), findsNothing);

    await tester.tap(find.byKey(_button));
    await _settle(tester);
    expect(find.byKey(_enlarged), findsOneWidget);
    final overlay = env.probe.lastConfig!.overlay;
    expect(overlay.isResult, isTrue);
    expect(overlay.linePath, isNotNull);
    expect(env.probe.lastConfig!.fitPadding, isNotNull);
    expect(find.byKey(const ValueKey('fake-map')), findsOneWidget);
  });

  group('narrow layout (< 900): the phone screen has no enlarge button', () {
    testWidgets('no "enlarge map" button (tabs instead)', (tester) async {
      await openPlaying(tester, size: const Size(800, 900));
      expect(find.byKey(_button), findsNothing);
      expect(find.byKey(_enlarged), findsNothing);
    });
  });
}
