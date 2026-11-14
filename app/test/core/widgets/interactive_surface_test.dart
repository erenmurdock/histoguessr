import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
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
    'keyboard focus shows a 2px accentLight ring outside the visual',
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
      // Ring is 2px larger than the visual on every side.
      expect(tester.getSize(ring), const Size(14, 14));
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
}
