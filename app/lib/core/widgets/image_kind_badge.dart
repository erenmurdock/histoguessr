import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_opacity.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_text_styles.dart';
import 'dashed_border.dart';

enum ImageKind { real, ai }

/// Label shown over an image: real archive photo or AI recreation.
class ImageKindBadge extends StatelessWidget {
  const ImageKindBadge({super.key, required this.kind, required this.label});

  static const double _verticalPadding = 6;
  static const double _horizontalPadding = 12;
  static const double _iconGap = 6;

  final ImageKind kind;
  final String label;

  @override
  Widget build(BuildContext context) {
    final real = kind == ImageKind.real;
    Widget badge = Container(
      padding: const EdgeInsets.symmetric(
        vertical: _verticalPadding,
        horizontal: _horizontalPadding,
      ),
      decoration: BoxDecoration(
        color: AppColors.background.withValues(alpha: AppOpacity.overlay),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: real
            ? Border.all(
                width: AppSizes.borderWidth,
                color: AppColors.borderStrong,
              )
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            real ? LucideIcons.camera : LucideIcons.sparkles,
            size: AppSizes.icon14,
            color: real ? AppColors.accent : AppColors.textMuted,
          ),
          const SizedBox(width: _iconGap),
          Text(
            label,
            maxLines: 1,
            style: AppTextStyles.caption.copyWith(
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
    if (!real) {
      badge = DashedBorder(
        color: AppColors.textMuted,
        radius: AppRadius.pill,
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
