import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';

class InfoPill extends StatelessWidget {
  const InfoPill({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.highlighted = false,
    this.semanticLabel,
  });

  static const double _horizontalPadding = 14;

  final String label;
  final String value;
  final IconData? icon;
  final bool highlighted;

  /// Overrides the spoken text (default: "label value"). An empty [label]
  /// shows only the value (e.g. the countdown pill).
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: semanticLabel ?? '$label $value',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(
          vertical: AppSpacing.s8,
          horizontal: _horizontalPadding,
        ),
        decoration: BoxDecoration(
          color: highlighted ? AppColors.surfaceRaised : AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(
            width: AppSizes.borderWidth,
            color: highlighted ? AppColors.borderStrong : AppColors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: AppSizes.icon16, color: AppColors.accent),
              const SizedBox(width: AppSpacing.s8),
            ],
            if (label.isNotEmpty) ...[
              Text(
                label,
                maxLines: 1,
                style: AppTextStyles.labelSmall.copyWith(
                  fontWeight: FontWeight.w400,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(width: AppSpacing.s8),
            ],
            Text(
              value,
              maxLines: 1,
              style: AppTextStyles.body.copyWith(
                fontWeight: FontWeight.w700,
                color: highlighted
                    ? AppColors.accentLight
                    : AppColors.textPrimary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
