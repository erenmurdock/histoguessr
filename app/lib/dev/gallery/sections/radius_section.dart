import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../gallery_section.dart';

class RadiusSection extends StatelessWidget {
  const RadiusSection({super.key});

  @override
  Widget build(BuildContext context) {
    return galleryWrap([
      for (final r in AppRadius.all)
        Column(
          children: [
            Container(
              width: 80,
              height: 56,
              decoration: BoxDecoration(
                color: AppColors.surfaceRaised,
                border: Border.all(color: AppColors.accent),
                borderRadius: BorderRadius.circular(r),
              ),
            ),
            const SizedBox(height: AppSpacing.s4),
            Text('${r.toInt()}', style: AppTextStyles.caption),
          ],
        ),
    ]);
  }
}
