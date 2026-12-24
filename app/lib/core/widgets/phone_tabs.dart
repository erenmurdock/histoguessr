import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_text_styles.dart';
import 'interactive_surface.dart';

/// "Ne zaman? / Nerede?" switch of the phone guess screen (A12.2): a raised
/// navy tray with 5 px padding; the selected tab is white with navy text.
class PhoneTabs extends StatelessWidget {
  const PhoneTabs({
    super.key,
    required this.labels,
    required this.selected,
    required this.onChanged,
    required this.semanticLabel,
    this.semanticValues,
    this.tabKeys,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;
  final String semanticLabel;

  /// Spoken current value of each tab ("MS 1909", the pin); optional.
  final List<String>? semanticValues;

  /// Optional keys put around each tab (the first-game tour finds them).
  final List<GlobalKey?>? tabKeys;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      role: SemanticsRole.tabBar,
      label: semanticLabel,
      child: Container(
        padding: const EdgeInsets.all(AppSizes.phoneTabPadding),
        decoration: BoxDecoration(
          color: AppColors.dockRaised,
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: Row(
          children: [
            for (var i = 0; i < labels.length; i++) ...[
              if (i > 0) const SizedBox(width: AppSizes.phoneTabPadding),
              Expanded(
                child: KeyedSubtree(
                  key: tabKeys != null && i < tabKeys!.length
                      ? tabKeys![i]
                      : null,
                  child: _tab(i),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _tab(int i) {
    final isSelected = i == selected;
    final value = semanticValues?[i];
    return InteractiveSurface(
      key: ValueKey('phone-tab-$i'),
      semanticLabel: value == null ? labels[i] : '${labels[i]} $value',
      selected: isSelected,
      semanticsRole: SemanticsRole.tab,
      radius: AppRadius.input,
      onTap: () => onChanged(i),
      builder: (context, hovered) => Container(
        height: AppSizes.phoneTabHeight,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected ? AppColors.surface : null,
          borderRadius: BorderRadius.circular(AppRadius.input),
        ),
        child: Text(
          labels[i],
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.phoneTab.copyWith(
            color: isSelected ? AppColors.textPrimary : AppColors.onDock,
          ),
        ),
      ),
    );
  }
}
