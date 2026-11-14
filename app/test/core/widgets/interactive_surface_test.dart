import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/theme/app_radius.dart';
import 'package:histoguessr/core/theme/app_sizes.dart';
import 'package:histoguessr/core/widgets/interactive_surface.dart';

import 'test_helpers.dart';

Widget _surface({
  VoidCallback? onTap,
  bool? selected,
  Size size = const Size(10, 10),
}) {
  return InteractiveSurface(
    semanticLabel: 'surface',
    onTap: onTap,
    selected: selected,
    builder: (context, hovered) => Container(
      key: const ValueKey('visual'),
      width: size.width,
      height: size.height,
      color: hovered ? Colors.red : Colors.blue,
    ),
  );
}

void main() {
  testWidgets('tap calls onTap', (tester) async {
    var taps = 0;
    await pumpApp(tester, _surface(onTap: () => taps++));
    await tester.tap(find.byType(InteractiveSurface));
    expect(taps, 1);
  });

  testWidgets('hit area is at least 44x44 even for a tiny visual', (
    tester,
  ) async {
    await pumpApp(tester, _surface(onTap: () {}));
    expectMinTouchTarget(tester, find.byType(InteractiveSurface));
    expect(
      tester.getSize(find.byKey(const ValueKey('visual'))),
      const Size(10, 10),
    );
  });

  testWidgets('disabled: not tappable, 40% opacity, no hover', (tester) async {
    await pumpApp(tester, _surface());
    await tester.tap(find.byType(InteractiveSurface), warnIfMissed: false);
    expect(tester.widget<Opacity>(find.byType(Opacity)).opacity, 0.4);
    await hoverOver(tester, find.byType(InteractiveSurface));
    expect(
      tester.widget<Container>(find.byKey(const ValueKey('visual'))).color,
      Colors.blue,
    );
  });

  testWidgets('hover is reported to the builder', (tester) async {
    await pumpApp(tester, _surface(onTap: () {}));
    await hoverOver(tester, find.byType(InteractiveSurface));
    expect(
      tester.widget<Container>(find.byKey(const ValueKey('visual'))).color,
      Colors.red,
    );
  });

  testWidgets(
    'keyboard focus shows a 2px accentLight ring, 2px away from the visual',
    (tester) async {
      await pumpApp(tester, _surface(onTap: () {}));
      expect(find.byKey(const ValueKey('focus-ring')), findsNothing);
      await focusWithKeyboard(tester);
      final ring = find.byKey(const ValueKey('focus-ring'));
      expect(ring, findsOneWidget);
      final deco = tester.widget<DecoratedBox>(
        find.descendant(of: ring, matching: find.byType(DecoratedBox)),
      );
      final border = (deco.decoration as BoxDecoration).border! as Border;
      expect(border.top.color, AppColors.accentLight);
      expect(border.top.width, 2);
      // Ring = visual + 2px gap + 2px ring on every side; layout unchanged.
      expect(tester.getSize(ring), const Size(18, 18));
      expect(
        tester.getSize(find.byType(InteractiveSurface)),
        const Size(44, 44),
      );
    },
  );

  testWidgets('mouse click does not show the focus ring', (tester) async {
    await pumpApp(tester, _surface(onTap: () {}));
    await tester.tap(find.byType(InteractiveSurface));
    await tester.pump();
    expect(find.byKey(const ValueKey('focus-ring')), findsNothing);
  });

  testWidgets('Enter activates the focused surface', (tester) async {
    var taps = 0;
    await pumpApp(tester, _surface(onTap: () => taps++));
    await focusWithKeyboard(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(taps, 1);
  });

  testWidgets('disabled surface is not focusable', (tester) async {
    await pumpApp(tester, _surface());
    await focusWithKeyboard(tester);
    expect(find.byKey(const ValueKey('focus-ring')), findsNothing);
  });

  testWidgets('semantics: label, selected, enabled', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, _surface(onTap: () {}, selected: true));
    expect(
      tester.getSemantics(find.byType(InteractiveSurface)),
      isSemantics(
        label: 'surface',
        isButton: true,
        isSelected: true,
        isEnabled: true,
        hasTapAction: true,
      ),
    );
    handle.dispose();
  });

  group('focus ring gap and radius', () {
    Future<DecoratedBox> pumpFocused(
      WidgetTester tester, {
      required double radius,
      required Size size,
      BoxShape shape = BoxShape.rectangle,
    }) async {
      await pumpApp(
        tester,
        InteractiveSurface(
          semanticLabel: 's',
          onTap: () {},
          radius: radius,
          builder: (context, hovered) => Container(
            key: const ValueKey('visual'),
            width: size.width,
            height: size.height,
            color: Colors.blue,
          ),
        ),
      );
      await focusWithKeyboard(tester);
      return tester.widget<DecoratedBox>(
        find.descendant(
          of: find.byKey(const ValueKey('focus-ring')),
          matching: find.byType(DecoratedBox),
        ),
      );
    }

    testWidgets('ring sits 2px away from the visual on every side', (
      tester,
    ) async {
      await pumpFocused(tester, radius: 10, size: const Size(100, 50));
      final visual = tester.getRect(find.byKey(const ValueKey('visual')));
      final ring = tester.getRect(find.byKey(const ValueKey('focus-ring')));
      // 2px empty gap + 2px ring stroke.
      expect(visual.left - ring.left, 4);
      expect(visual.top - ring.top, 4);
      expect(ring.right - visual.right, 4);
      expect(ring.bottom - visual.bottom, 4);
    });

    testWidgets('ring radius = component radius + gap + ring width', (
      tester,
    ) async {
      final box = await pumpFocused(
        tester,
        radius: 10,
        size: const Size(100, 50),
      );
      final deco = box.decoration as BoxDecoration;
      expect(deco.borderRadius, BorderRadius.circular(14));
      expect(focusRingRadius(10), 14);
      // Inner edge of the ring follows the component radius + gap.
      expect(
        focusRingRadius(10) - AppSizes.focusRingWidth,
        10 + AppSizes.focusRingGap,
      );
    });

    testWidgets('the gap is transparent (nothing painted in it)', (
      tester,
    ) async {
      final box = await pumpFocused(
        tester,
        radius: 10,
        size: const Size(100, 50),
      );
      final deco = box.decoration as BoxDecoration;
      expect(deco.color, isNull);
      expect(deco.gradient, isNull);
      expect(deco.boxShadow, isNull);
      expect((deco.border! as Border).top.color, AppColors.accentLight);
    });

    testWidgets('pill stays a pill', (tester) async {
      final box = await pumpFocused(
        tester,
        radius: AppRadius.pill,
        size: const Size(120, 44),
      );
      final r = (box.decoration as BoxDecoration).borderRadius!
          .resolve(TextDirection.ltr)
          .topLeft
          .x;
      final ring = tester.getSize(find.byKey(const ValueKey('focus-ring')));
      // Radius is at least half the height, so the ends are fully round.
      expect(r, greaterThanOrEqualTo(ring.height / 2));
    });

    testWidgets('circle stays a circle', (tester) async {
      final box = await pumpFocused(
        tester,
        radius: 22,
        size: const Size(44, 44),
      );
      final r = (box.decoration as BoxDecoration).borderRadius!
          .resolve(TextDirection.ltr)
          .topLeft
          .x;
      final ring = tester.getSize(find.byKey(const ValueKey('focus-ring')));
      expect(ring, const Size(52, 52));
      // 22 + 2 + 2 = 26 = half of 52 -> a perfect circle.
      expect(r, ring.width / 2);
    });

    testWidgets('layout does not change when focused', (tester) async {
      await pumpApp(
        tester,
        InteractiveSurface(
          semanticLabel: 's',
          onTap: () {},
          radius: 10,
          builder: (context, hovered) => const SizedBox(width: 100, height: 50),
        ),
      );
      final before = tester.getRect(find.byType(InteractiveSurface));
      await focusWithKeyboard(tester);
      expect(find.byKey(const ValueKey('focus-ring')), findsOneWidget);
      expect(tester.getRect(find.byType(InteractiveSurface)), before);
    });
  });
}
