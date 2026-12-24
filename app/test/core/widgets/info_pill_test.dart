import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/widgets/info_pill.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'test_helpers.dart';

void main() {
  final root = find.byType(InfoPill);

  testWidgets('default colors, padding, text styles', (tester) async {
    await pumpApp(tester, const InfoPill(label: 'Round', value: '3/5'));
    final c = firstContainer(tester, root);
    expect(c.padding, const EdgeInsets.symmetric(vertical: 8, horizontal: 14));
    final d = c.decoration! as BoxDecoration;
    expect(d.color, AppColors.surface);
    expect(borderColorOf(d), AppColors.border);
    expect(d.borderRadius, BorderRadius.circular(5));
    final label = textStyleOf(tester, 'Round');
    expect(label.fontSize, 14);
    expect(label.color, AppColors.textMuted);
    final value = textStyleOf(tester, '3/5');
    expect(value.fontSize, 16);
    expect(value.fontWeight, FontWeight.w700);
    expect(value.color, AppColors.textPrimary);
    expect(value.fontFeatures, contains(const FontFeature.tabularFigures()));
    expect(find.byType(Icon), findsNothing);
  });

  testWidgets('highlighted variant', (tester) async {
    await pumpApp(
      tester,
      const InfoPill(label: 'Round', value: '3/5', highlighted: true),
    );
    final d = boxDecoration(tester, root);
    expect(d.color, AppColors.surfaceRaised);
    expect(borderColorOf(d), AppColors.borderStrong);
    expect(textStyleOf(tester, '3/5').color, AppColors.accentText);
  });

  testWidgets('optional leading icon: 16px accentText, 8px gaps', (
    tester,
  ) async {
    await pumpApp(
      tester,
      const InfoPill(label: 'Time', value: '0:42', icon: LucideIcons.clock),
    );
    final icon = tester.widget<Icon>(find.byType(Icon));
    expect(icon.size, 16);
    expect(icon.color, AppColors.accentText);
    final iconRect = tester.getRect(find.byType(Icon));
    final labelRect = tester.getRect(find.text('Time'));
    final valueRect = tester.getRect(find.text('0:42'));
    expect(labelRect.left - iconRect.right, 8);
    expect(valueRect.left - labelRect.right, 8);
  });

  testWidgets('semantics merges label and value', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, const InfoPill(label: 'Round', value: '3/5'));
    expect(tester.getSemantics(root), isSemantics(label: 'Round 3/5'));
    handle.dispose();
  });
}
