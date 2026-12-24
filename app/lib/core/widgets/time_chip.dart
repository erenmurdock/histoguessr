import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';

/// Remaining round time ("1:24") in a yellow box (A12.2): kept apart from
/// the score board so the two numbers never read as one.
class TimeChip extends StatelessWidget {
  const TimeChip({super.key, required this.text, this.semanticLabel});

  final String text;
  final String? semanticLabel;

  static const EdgeInsets padding = EdgeInsets.symmetric(
    horizontal: AppSpacing.s10,
    vertical: AppSpacing.s6,
  );

  /// Laid-out width of a chip showing [text].
  static double widthFor(String text) {
    final p = TextPainter(
      text: TextSpan(text: text, style: AppTextStyles.phoneTime),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    return p.width + padding.horizontal;
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: semanticLabel ?? text,
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          color: AppColors.accent,
          borderRadius: BorderRadius.circular(AppRadius.flap),
        ),
        child: Text(text, style: AppTextStyles.phoneTime, maxLines: 1),
      ),
    );
  }
}
