import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/widgets/select_chip.dart';

import 'test_helpers.dart';

void main() {
  final root = find.byType(SelectChip);

  testWidgets('selected colors', (tester) async {
    await pumpApp(
      tester,
      SelectChip(label: 'Ancient', selected: true, onTap: () {}),
    );
    final d = boxDecoration(tester, root);
    expect(d.color, AppColors.accent);
    expect(borderColorOf(d), AppColors.accentText);
    expect(textStyleOf(tester, 'Ancient').color, AppColors.onAccent);
  });

  testWidgets('unselected colors and hover border', (tester) async {
    await pumpApp(
      tester,
      SelectChip(label: 'Ancient', selected: false, onTap: () {}),
    );
    var d = boxDecoration(tester, root);
    expect(d.color, isNull);
    expect(borderColorOf(d), AppColors.border);
    expect(textStyleOf(tester, 'Ancient').color, AppColors.textPrimary);
    await hoverOver(tester, root);
    d = boxDecoration(tester, root);
    expect(borderColorOf(d), AppColors.borderStrong);
  });

  testWidgets('shape and text', (tester) async {
    await pumpApp(
      tester,
      SelectChip(label: 'Ancient', selected: false, onTap: () {}),
    );
    final d = boxDecoration(tester, root);
    expect(d.borderRadius, BorderRadius.circular(5));
    expect(
      firstContainer(tester, root).padding,
      const EdgeInsets.symmetric(horizontal: 16),
    );
    expect(textStyleOf(tester, 'Ancient').fontWeight, FontWeight.w600);
    expect(textStyleOf(tester, 'Ancient').fontSize, 15);
    expectMinTouchTarget(tester, root);
  });

  testWidgets('sub label: 6px gap, 80% opacity, weight 500', (tester) async {
    await pumpApp(
      tester,
      SelectChip(
        label: 'Medieval',
        subLabel: '500-1500',
        selected: true,
        onTap: () {},
      ),
    );
    final sub = textStyleOf(tester, '500-1500');
    expect(sub.fontWeight, FontWeight.w500);
    expect(sub.color, AppColors.onAccent.withValues(alpha: 0.8));
    final gap =
        tester.getRect(find.text('500-1500')).left -
        tester.getRect(find.text('Medieval')).right;
    expect(gap, 6);
  });

  testWidgets('onTap is called', (tester) async {
    var n = 0;
    await pumpApp(
      tester,
      SelectChip(label: 'A', selected: false, onTap: () => n++),
    );
    await tester.tap(root);
    expect(n, 1);
  });

  testWidgets('disabled is not tappable', (tester) async {
    await pumpApp(
      tester,
      const SelectChip(label: 'A', selected: false, onTap: null),
    );
    expect(tester.widget<Opacity>(find.byType(Opacity)).opacity, 0.4);
    await hoverOver(tester, root);
    expect(borderColorOf(boxDecoration(tester, root)), AppColors.border);
  });

  testWidgets('selected state is exposed to semantics', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, SelectChip(label: 'A', selected: true, onTap: () {}));
    expect(
      tester.getSemantics(root),
      isSemantics(label: 'A', isButton: true, isSelected: true),
    );
    handle.dispose();
  });
}
