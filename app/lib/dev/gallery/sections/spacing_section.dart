import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';

class SpacingSection extends StatelessWidget {
  const SpacingSection({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final s in AppSpacing.all)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.s8),
            child: Row(
              children: [
                SizedBox(
                  width: 64,
                  child: Text('${s.toInt()}', style: AppTextStyles.label),
                ),
                Container(width: s, height: 16, color: AppColors.accent),
              ],
            ),
          ),
      ],
    );
  }
}
