import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_sizes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../hints_block.dart';

/// Revealed hints over the left side of the desktop guess photo (A12.2):
/// a white panel at most [AppSizes.hintsPanelMaxWidth] wide, as tall as its
/// cards up to the height it is given (then the list scrolls inside), with a
/// collapse button in its title row.
class HintsPanel extends StatelessWidget {
  const HintsPanel({
    super.key,
    required this.hints,
    required this.title,
    required this.semanticTitle,
    required this.collapsed,
    required this.onToggle,
    required this.collapseLabel,
    required this.expandLabel,
    this.enterAfter,
  });

  final List<HintLine> hints;
  final String title;
  final String semanticTitle;
  final bool collapsed;
  final VoidCallback onToggle;
  final String collapseLabel;
  final String expandLabel;

  /// See [GuessHintsList.enterAfter].
  final int? enterAfter;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('hints-panel'),
      constraints: const BoxConstraints(maxWidth: AppSizes.hintsPanelMaxWidth),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s12,
        AppSpacing.s6,
        AppSpacing.s6,
        AppSpacing.s12,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '$title (${hints.length})',
                  style: AppTextStyles.overlayLabel,
                  maxLines: 1,
                ),
              ),
              AppIconButton(
                key: const ValueKey('hints-panel-toggle'),
                icon: collapsed
                    ? LucideIcons.chevronDown
                    : LucideIcons.chevronUp,
                semanticLabel: collapsed ? expandLabel : collapseLabel,
                variant: AppIconButtonVariant.surface,
                size: AppIconButtonSize.medium44,
                onPressed: onToggle,
              ),
            ],
          ),
          if (!collapsed)
            Flexible(
              child: Padding(
                padding: const EdgeInsets.only(right: AppSpacing.s6),
                child: GuessHintsList(
                  hints: hints,
                  semanticTitle: semanticTitle,
                  enterAfter: enterAfter,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
