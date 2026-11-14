import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';

class TextStylesSection extends StatelessWidget {
  const TextStylesSection({super.key});

  static const Map<String, TextStyle> styles = {
    'display': AppTextStyles.display,
    'headline1': AppTextStyles.headline1,
    'headline2': AppTextStyles.headline2,
    'headline3': AppTextStyles.headline3,
    'title1': AppTextStyles.title1,
    'title2': AppTextStyles.title2,
    'title3': AppTextStyles.title3,
    'scoreHero': AppTextStyles.scoreHero,
    'bodyLarge': AppTextStyles.bodyLarge,
    'body': AppTextStyles.body,
    'bodySmall': AppTextStyles.bodySmall,
    'label': AppTextStyles.label,
    'labelSmall': AppTextStyles.labelSmall,
    'button': AppTextStyles.button,
    'caption': AppTextStyles.caption,
    'overline': AppTextStyles.overline,
    'tiny': AppTextStyles.tiny,
  };

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final e in styles.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.s16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${e.key} · ${e.value.fontFamily} '
                  '${e.value.fontWeight?.value} ${e.value.fontSize}',
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.textMuted,
                  ),
                ),
                Text(
                  e.key == 'scoreHero'
                      ? '9,876 / 10,000'
                      : 'Roma İmparatorluğu 1453',
                  style: e.value,
                ),
              ],
            ),
          ),
      ],
    );
  }
}
