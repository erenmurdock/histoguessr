import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'interactive_surface.dart';
import 'segmented_control.dart';

/// Pill-less tab switcher. Each tab is 40px tall visually but its hit area
/// fills the 48px container, so it is always at least 44px tall.
class SegmentedTabs<T> extends StatelessWidget {
  const SegmentedTabs({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    required this.semanticLabel,
  });

  static const double _tabHeight = 40;
  static const double _tabRadius = AppRadius.button;
  static const double _tabHorizontalPadding = 18;

  final List<SegmentedOption<T>> options;
  final T value;
  final ValueChanged<T>? onChanged;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: semanticLabel,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s4),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(
            width: AppSizes.borderWidth,
            color: AppColors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [for (final o in options) _tab(o)],
        ),
      ),
    );
  }

  Widget _tab(SegmentedOption<T> option) {
    final selected = option.value == value;
    const slot = _tabHeight + 2 * AppSpacing.s4;
    return InteractiveSurface(
      semanticLabel: option.label,
      selected: selected,
      radius: _tabRadius,
      focusRingInset: const EdgeInsets.symmetric(vertical: AppSpacing.s4),
      onTap: onChanged == null ? null : () => onChanged!(option.value),
      builder: (context, hovered) {
        return SizedBox(
          height: slot,
          child: Center(
            child: Container(
              height: _tabHeight,
              padding: const EdgeInsets.symmetric(
                horizontal: _tabHorizontalPadding,
              ),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? AppColors.surfaceRaised : null,
                borderRadius: BorderRadius.circular(_tabRadius),
                border: selected
                    ? Border.all(
                        width: AppSizes.borderWidth,
                        color: AppColors.borderStrong,
                      )
                    : null,
              ),
              child: Text(
                option.label,
                maxLines: 1,
                style: AppTextStyles.label.copyWith(
                  color: (selected || hovered)
                      ? AppColors.textPrimary
                      : AppColors.textSecondary,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
