import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';

/// Game Over summary (A5.5): title and one sentence on the left, the total on
/// the right; wraps on narrow screens.
class GameSummaryCard extends StatelessWidget {
  const GameSummaryCard({
    super.key,
    required this.title,
    required this.sentence,
    required this.totalText,
    required this.maxText,
  });

  final String title;

  /// "Best round: ... Hardest: ..."; null/empty hides the line.
  final String? sentence;
  final String totalText;

  /// "/ 50.000".
  final String maxText;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.s28),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          width: AppSizes.borderWidth,
          color: AppColors.border,
        ),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.s24,
        runSpacing: AppSpacing.s16,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  child: Text(title, style: AppTextStyles.gameOverTitle),
                ),
                if (sentence != null && sentence!.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.s8),
                  Text(
                    sentence!,
                    style: AppTextStyles.body.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Semantics(
            container: true,
            label: '$totalText $maxText',
            excludeSemantics: true,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    totalText,
                    style: AppTextStyles.scoreHero.copyWith(
                      color: AppColors.accentText,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s8),
                  Text(
                    maxText,
                    style: AppTextStyles.body.copyWith(
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
