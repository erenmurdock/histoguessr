import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_text_styles.dart';
import 'dashed_border.dart';

enum StatusBadgeVariant { filled, outline, neutral, dashed }

class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    this.variant = StatusBadgeVariant.filled,
  });

  static const double _height = 26;
  static const double _horizontalPadding = 10;

  final String label;
  final StatusBadgeVariant variant;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, border) = switch (variant) {
      StatusBadgeVariant.filled => (
        AppColors.accent,
        AppColors.onAccent,
        null as Color?,
      ),
      StatusBadgeVariant.outline => (
        null as Color?,
        AppColors.accentText,
        AppColors.accentText,
      ),
      StatusBadgeVariant.neutral => (
        AppColors.surfaceRaised,
        AppColors.textSecondary,
        AppColors.border,
      ),
      StatusBadgeVariant.dashed => (
        null as Color?,
        AppColors.textSecondary,
        null as Color?,
      ),
    };

    Widget badge = Container(
      height: _height,
      padding: const EdgeInsets.symmetric(horizontal: _horizontalPadding),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.small),
        border: border == null
            ? null
            : Border.all(width: AppSizes.borderWidth, color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.caption.copyWith(
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );

    if (variant == StatusBadgeVariant.dashed) {
      badge = DashedBorder(
        color: AppColors.textMuted,
        radius: AppRadius.small,
        child: badge,
      );
    }
    return Semantics(
      container: true,
      label: label,
      excludeSemantics: true,
      child: badge,
    );
  }
}
