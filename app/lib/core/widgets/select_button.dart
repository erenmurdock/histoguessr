import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_page_theme.dart';
import '../theme/app_radius.dart';
import '../theme/app_room_theme.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import 'interactive_surface.dart';

/// Name, current value and a chevron (A13.5, phone): opens the choice.
class SelectButton extends StatelessWidget {
  const SelectButton({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InteractiveSurface(
    semanticLabel: '$label: $value',
    onTap: onTap,
    radius: AppRadius.button,
    builder: (context, hovered) => Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: AppRoomSizes.select),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s12,
        vertical: AppSpacing.s8,
      ),
      decoration: BoxDecoration(
        color: hovered ? AppColors.surfaceRaised : AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.button),
        border: Border.all(
          width: AppPageSizes.outlineWidth,
          color: AppColors.tileBorder,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  style: AppPageText.body(
                    AppPageSizes.tileSub,
                    height: 1.2,
                    color: AppColors.textSecondary,
                  ),
                ),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppPageText.body(
                    17,
                    weight: FontWeight.w700,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            LucideIcons.chevronDown,
            size: AppSizes.icon18,
            color: AppColors.textPrimary,
          ),
        ],
      ),
    ),
  );
}
