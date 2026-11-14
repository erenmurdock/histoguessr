import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/widgets/dashed_border.dart';
import 'package:histoguessr/core/widgets/image_kind_badge.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'test_helpers.dart';

void main() {
  final root = find.byType(ImageKindBadge);

  testWidgets('real: borderStrong border, camera icon in accent', (
    tester,
  ) async {
    await pumpApp(
      tester,
      const ImageKindBadge(kind: ImageKind.real, label: 'Photo'),
    );
    final c = firstContainer(tester, root);
    final d = c.decoration! as BoxDecoration;
    expect(d.color, AppColors.background.withValues(alpha: 0.85));
    expect(borderColorOf(d), AppColors.borderStrong);
    expect(d.borderRadius, BorderRadius.circular(999));
    expect(c.padding, const EdgeInsets.symmetric(vertical: 6, horizontal: 12));
    final icon = tester.widget<Icon>(find.byType(Icon));
    expect(icon.icon, LucideIcons.camera);
    expect(icon.color, AppColors.accent);
    expect(icon.size, 14);
    expect(find.byType(DashedBorder), findsNothing);
    final s = textStyleOf(tester, 'Photo');
    expect(s.color, AppColors.textPrimary);
    expect(s.fontWeight, FontWeight.w600);
    expect(s.fontSize, 12);
    expect(
      tester.getRect(find.text('Photo')).left -
          tester.getRect(find.byType(Icon)).right,
      6,
    );
  });

  testWidgets('ai: dashed textMuted border, sparkles icon in textMuted', (
    tester,
  ) async {
    await pumpApp(
      tester,
      const ImageKindBadge(kind: ImageKind.ai, label: 'AI'),
    );
    final d = boxDecoration(tester, root);
    expect(d.border, isNull);
    final icon = tester.widget<Icon>(find.byType(Icon));
    expect(icon.icon, LucideIcons.sparkles);
    expect(icon.color, AppColors.textMuted);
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

  testWidgets('semantics label', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(
      tester,
      const ImageKindBadge(kind: ImageKind.real, label: 'Photo'),
    );
    expect(tester.getSemantics(root), isSemantics(label: 'Photo'));
    handle.dispose();
  });
}
