import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/widgets/nav_link.dart';

import 'test_helpers.dart';

void main() {
  final root = find.byType(NavLink);

  testWidgets('normal: textPrimary, 500, Inter 15, hover accentLight', (
    tester,
  ) async {
    await pumpApp(tester, NavLink(label: 'Play', onTap: () {}));
    var s = textStyleOf(tester, 'Play');
    expect(s.color, AppColors.textPrimary);
    expect(s.fontWeight, FontWeight.w500);
    expect(s.fontSize, 15);
    expect(s.fontFamily, 'Inter');
    await hoverOver(tester, root);
    s = textStyleOf(tester, 'Play');
    expect(s.color, AppColors.accentLight);
  });

  testWidgets('active: accent, 600', (tester) async {
    await pumpApp(tester, NavLink(label: 'Play', active: true, onTap: () {}));
    final s = textStyleOf(tester, 'Play');
    expect(s.color, AppColors.accent);
    expect(s.fontWeight, FontWeight.w600);
  });

  testWidgets('padding 12 / 14 and min 44px', (tester) async {
    await pumpApp(tester, NavLink(label: 'Play', onTap: () {}));
    final padding = tester.widget<Padding>(
      find.descendant(of: root, matching: find.byType(Padding)).first,
    );
    expect(
      padding.padding,
      const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
    );
    expectMinTouchTarget(tester, root);
  });

  testWidgets('onTap is called; null is disabled', (tester) async {
    var n = 0;
    await pumpApp(tester, NavLink(label: 'Play', onTap: () => n++));
    await tester.tap(root);
    expect(n, 1);
  });

  testWidgets('disabled does not react', (tester) async {
    await pumpApp(tester, const NavLink(label: 'Play', onTap: null));
    expect(tester.widget<Opacity>(find.byType(Opacity)).opacity, 0.4);
    await hoverOver(tester, root);
    expect(textStyleOf(tester, 'Play').color, AppColors.textPrimary);
  });

  testWidgets('semantics: link, selected when active', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, NavLink(label: 'Play', active: true, onTap: () {}));
    expect(
      tester.getSemantics(root),
      isSemantics(label: 'Play', isLink: true, isSelected: true),
    );
    handle.dispose();
  });
}
