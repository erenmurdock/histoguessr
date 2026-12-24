import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'dashed_border.dart';

/// Pill badge of the admin image table (A8.2b): 26 px high, 12/700 text.
/// Kind: AI = dashed muted border, Real = solid strong border. Status:
/// published = accent fill, in review = accent outline, draft = dark neutral.
class PoolBadge extends StatelessWidget {
  const PoolBadge._({
    super.key,
    required this.label,
    required this.foreground,
    this.background,
    this.border,
    this.dashed = false,
  });

  const PoolBadge.kindReal({Key? key, required String label})
    : this._(
        key: key,
        label: label,
        foreground: AppColors.textPrimary,
        border: AppColors.borderStrong,
      );

  const PoolBadge.kindAi({Key? key, required String label})
    : this._(
        key: key,
        label: label,
        foreground: AppColors.textSecondary,
        dashed: true,
      );

  const PoolBadge.published({Key? key, required String label})
    : this._(
        key: key,
        label: label,
        foreground: AppColors.onAccent,
        background: AppColors.accent,
      );

  const PoolBadge.review({Key? key, required String label})
    : this._(
        key: key,
        label: label,
        foreground: AppColors.accentText,
        border: AppColors.accentText,
      );

  const PoolBadge.draft({Key? key, required String label})
    : this._(
        key: key,
        label: label,
        foreground: AppColors.textSecondary,
        background: AppColors.badgeDraft,
        border: AppColors.border,
      );

  final String label;
  final Color foreground;
  final Color? background;
  final Color? border;
  final bool dashed;

  @override
  Widget build(BuildContext context) {
    Widget badge = Container(
      height: AppSizes.adminBadgeHeight,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s10),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.small),
        border: border == null
            ? null
            : Border.all(width: AppSizes.borderWidth, color: border!),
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
                color: foreground,
              ),
            ),
          ),
        ],
      ),
    );
    if (dashed) {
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
