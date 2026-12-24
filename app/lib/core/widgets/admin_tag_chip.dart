import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'interactive_surface.dart';

/// A tag of the admin image form (A8.3c-2b): raised surface, strong border,
/// fully round; the remove button has a label of its own and a 44 px target.
class AdminTagChip extends StatelessWidget {
  const AdminTagChip({
    super.key,
    required this.tag,
    required this.removeLabel,
    required this.onRemove,
  });

  final String tag;

  /// Accessible name of the remove button ("Remove the tag …").
  final String removeLabel;

  /// Null = read only (no remove button).
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: AppSizes.minTouchTarget),
      padding: const EdgeInsets.only(left: AppSpacing.s14),
      decoration: BoxDecoration(
        color: AppColors.surfaceRaised,
        borderRadius: BorderRadius.circular(AppRadius.small),
        border: Border.all(color: AppColors.borderStrong),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              tag,
              style: AppTextStyles.body.copyWith(
                color: AppColors.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          InteractiveSurface(
            semanticLabel: removeLabel,
            radius: AppRadius.small,
            onTap: onRemove,
            builder: (context, hovered) => SizedBox(
              width: AppSizes.minTouchTarget,
              height: AppSizes.minTouchTarget,
              child: Icon(
                LucideIcons.x,
                size: 16,
                color: hovered ? AppColors.accentText : AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
