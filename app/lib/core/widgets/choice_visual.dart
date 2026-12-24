import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_opacity.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';

/// Shared look of SelectChip and SegmentedControl options.
class ChoiceVisual extends StatelessWidget {
  const ChoiceVisual({
    super.key,
    required this.label,
    required this.selected,
    required this.hovered,
    required this.radius,
    this.subLabel,
    this.expand = false,
  });

  final String label;
  final String? subLabel;
  final bool selected;
  final bool hovered;
  final double radius;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AppColors.onAccent : AppColors.textPrimary;
    final border = selected
        ? AppColors.accentText
        : (hovered ? AppColors.borderStrong : AppColors.border);
    return Container(
      constraints: const BoxConstraints(minHeight: AppSizes.minTouchTarget),
      width: expand ? double.infinity : null,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
      decoration: BoxDecoration(
        color: selected ? AppColors.accent : null,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(width: AppSizes.borderWidth, color: border),
      ),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.label.copyWith(color: fg),
            ),
          ),
          if (subLabel != null) ...[
            const SizedBox(width: 6),
            Text(
              subLabel!,
              maxLines: 1,
              style: AppTextStyles.label.copyWith(
                fontWeight: FontWeight.w500,
                color: fg.withValues(alpha: AppOpacity.subLabel),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
