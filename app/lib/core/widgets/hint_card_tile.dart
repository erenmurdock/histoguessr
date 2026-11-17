import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'app_card.dart';

/// Small card for one revealed hint: numbered badge, title and body.
class HintCardTile extends StatelessWidget {
  const HintCardTile({
    super.key,
    required this.number,
    required this.title,
    required this.body,
    required this.semanticLabel,
    this.compact = false,
  });

  static const double _badgeSize = 24;

  final int number;
  final String title;
  final String body;

  /// Spoken text, e.g. "Hint 1: title. body".
  final String semanticLabel;

  /// Sidebar variant (guess screen): 13/600 title instead of 14/600.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: AppCard(
        variant: AppCardVariant.inset,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: _badgeSize,
              height: _badgeSize,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.surfaceRaised,
                borderRadius: BorderRadius.circular(AppRadius.pill),
                border: Border.all(
                  width: AppSizes.borderWidth,
                  color: AppColors.borderStrong,
                ),
              ),
              child: Text(
                '$number',
                style: AppTextStyles.labelSmall.copyWith(
                  color: AppColors.accentLight,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: compact
                        ? AppTextStyles.labelSmall
                        : AppTextStyles.label,
                  ),
                  const SizedBox(height: AppSpacing.s4),
                  Text(
                    body,
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
