import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../gallery_section.dart';

class ColorsSection extends StatelessWidget {
  const ColorsSection({super.key});

  static const Map<String, Color> colors = {
    'background': AppColors.background,
    'surface': AppColors.surface,
    'surfaceRaised': AppColors.surfaceRaised,
    'border': AppColors.border,
    'borderStrong': AppColors.borderStrong,
    'accent': AppColors.accent,
    'accentLight': AppColors.accentLight,
    'onAccent': AppColors.onAccent,
    'textPrimary': AppColors.textPrimary,
    'textSecondary': AppColors.textSecondary,
    'textMuted': AppColors.textMuted,
    'danger': AppColors.danger,
    'success': AppColors.success,
    'mapSea': AppColors.mapSea,
    'mapLand': AppColors.mapLand,
    'mapLandStroke': AppColors.mapLandStroke,
    'inactive': AppColors.inactive,
    'scoreHigh': AppColors.scoreHigh,
    'scoreMid': AppColors.scoreMid,
    'scoreLow': AppColors.scoreLow,
    'scoreNone': AppColors.scoreNone,
  };

  static String hex(Color c) {
    final v = c.toARGB32() & 0xFFFFFF;
    return '#${v.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  @override
  Widget build(BuildContext context) {
    return galleryWrap([
      for (final e in colors.entries)
        SizedBox(
          width: 160,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 56,
                decoration: BoxDecoration(
                  color: e.value,
                  borderRadius: BorderRadius.circular(AppRadius.small),
                  border: Border.all(color: AppColors.borderStrong),
                ),
              ),
              const SizedBox(height: AppSpacing.s8),
              Text(e.key, style: AppTextStyles.labelSmall),
              Text(
                hex(e.value),
                style: AppTextStyles.caption.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
    ]);
  }
}
