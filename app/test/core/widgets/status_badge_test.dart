import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/theme/app_text_styles.dart';
import 'package:histoguessr/core/widgets/dashed_border.dart';
import 'package:histoguessr/core/widgets/status_badge.dart';

import 'test_helpers.dart';

void main() {
  final root = find.byType(StatusBadge);

  final cases =
      <StatusBadgeVariant, (Color? bg, Color fg, Color? border, bool dashed)>{
        StatusBadgeVariant.filled: (
          AppColors.accent,
          AppColors.onAccent,
          null,
          false,
        ),
        StatusBadgeVariant.outline: (
          null,
          AppColors.accentText,
          AppColors.accentText,
          false,
        ),
        StatusBadgeVariant.neutral: (
          AppColors.surfaceRaised,
          AppColors.textSecondary,
          AppColors.border,
          false,
        ),
        StatusBadgeVariant.dashed: (null, AppColors.textSecondary, null, true),
      };

  cases.forEach((variant, c) {
    testWidgets('${variant.name}: colors and shape', (tester) async {
      await pumpApp(tester, StatusBadge(label: 'New', variant: variant));
      final d = boxDecoration(tester, root);
      expect(d.color, c.$1);
      expect(borderColorOf(d), c.$3);
      expect(d.borderRadius, BorderRadius.circular(5));
      final s = textStyleOf(tester, 'New');
      expect(s.color, c.$2);
      expect(s.fontWeight, FontWeight.w700);
      expect(s.fontSize, 13);
      expect(s.fontFamily, AppTextStyles.fontFamilyBody);
      expect(find.byType(DashedBorder), c.$4 ? findsOneWidget : findsNothing);
      expect(tester.getSize(root).height, 26);
      expect(
        firstContainer(tester, root).padding,
        const EdgeInsets.symmetric(horizontal: 10),
      );
    });
  });

  testWidgets('dashed border is 1px textMuted', (tester) async {
    await pumpApp(
      tester,
      const StatusBadge(label: 'New', variant: StatusBadgeVariant.dashed),
    );
    final painter =
        tester
                .widget<CustomPaint>(
                  find
                      .descendant(
                        of: find.byType(DashedBorder),
                        matching: find.byType(CustomPaint),
                      )
                      .first,
                )
                .foregroundPainter!
            as DashedBorderPainter;
    expect(painter.color, AppColors.textMuted);
    expect(painter.strokeWidth, 1);
  });

  testWidgets('long label in a 60px space is ellipsized without overflow', (
    tester,
  ) async {
    await pumpApp(
      tester,
      const SizedBox(
        width: 60,
        child: StatusBadge(label: 'A very long badge label that cannot fit'),
      ),
    );
    expect(tester.takeException(), isNull);
    final text = tester.widget<Text>(find.byType(Text));
    expect(text.overflow, TextOverflow.ellipsis);
    expect(text.maxLines, 1);
    expect(
      tester.getSize(find.byType(StatusBadge)).width,
      lessThanOrEqualTo(60),
    );
  });

  testWidgets('stays on one line', (tester) async {
    await pumpApp(
      tester,
      const StatusBadge(label: 'A very long badge label that never wraps'),
    );
    expect(tester.widget<Text>(find.byType(Text)).maxLines, 1);
    expect(tester.widget<Text>(find.byType(Text)).softWrap, isFalse);
    expect(tester.getSize(find.byType(StatusBadge)).height, 26);
  });

  testWidgets('semantics label', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, const StatusBadge(label: 'New'));
    expect(tester.getSemantics(root), isSemantics(label: 'New'));
    handle.dispose();
  });
}
