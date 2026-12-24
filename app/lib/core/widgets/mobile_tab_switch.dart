import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'interactive_surface.dart';

/// One tab of [MobileTabSwitch]: a small label over a value.
class MobileTabSpec {
  const MobileTabSpec({required this.label, required this.value});

  /// "When?" / "Where?".
  final String label;

  /// The current choice: the year, or the pin's coordinates.
  final String value;
}

/// Two-tab switch of the mobile guess screen (A9.1a, design 9): "When?" and
/// "Where?", each showing its current value. Semantics: tab bar, tabs with the
/// selected state.
class MobileTabSwitch extends StatelessWidget {
  const MobileTabSwitch({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onChanged,
    required this.semanticLabel,
  });

  final List<MobileTabSpec> tabs;
  final int selected;
  final ValueChanged<int> onChanged;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      role: SemanticsRole.tabBar,
      label: semanticLabel,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.s4),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(
            width: AppSizes.borderWidth,
            color: AppColors.border,
          ),
        ),
        child: Row(
          children: [
            for (var i = 0; i < tabs.length; i++) ...[
              if (i > 0) const SizedBox(width: AppSpacing.s6),
              Expanded(child: _tab(i)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _tab(int index) {
    final tab = tabs[index];
    final isSelected = index == selected;
    return InteractiveSurface(
      semanticLabel: '${tab.label} ${tab.value}',
      selected: isSelected,
      semanticsRole: SemanticsRole.tab,
      radius: AppRadius.small,
      onTap: () => onChanged(index),
      builder: (context, hovered) => Container(
        width: double.infinity,
        constraints: const BoxConstraints(
          minHeight: AppSizes.mobileTabMinHeight,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s8,
          vertical: AppSpacing.s6,
        ),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.surfaceRaised : null,
          borderRadius: BorderRadius.circular(AppRadius.small),
          border: isSelected
              ? Border.all(
                  width: AppSizes.borderWidth,
                  color: AppColors.accentText,
                )
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              tab.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.tiny.copyWith(
                fontWeight: FontWeight.w500,
                // Opaque tokens (A12.1): a translucent textSecondary fell
                // to 4.47 on white.
                color: isSelected
                    ? AppColors.textSecondary
                    : AppColors.textMuted,
              ),
            ),
            Text(
              tab.value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.body.copyWith(
                fontWeight: FontWeight.w700,
                height: 1.3,
                color: isSelected
                    ? AppColors.textPrimary
                    : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
