import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'brand_logo.dart';
import 'score_square.dart';

/// Ready-made texts of a [ScoreCard] (l10n happens outside the core widget).
class ScoreCardLabels {
  const ScoreCardLabels({
    required this.dateText,
    required this.totalText,
    required this.subtitle,
    required this.yearLabel,
    required this.locationLabel,
    required this.footer,
    required this.semanticLabel,
    required this.squareSemantic,
  });

  /// Top right: the play date.
  final String dateText;

  /// Formatted total ("33.841").
  final String totalText;

  /// "/ 50.000 · Günlük meydan okuma".
  final String subtitle;
  final String yearLabel;
  final String locationLabel;

  /// "histoguessr.com · Sen de dene".
  final String footer;

  /// One label for the whole card.
  final String semanticLabel;

  /// Label of one square, e.g. `(4200) => "4.200 puan"` (excluded from the
  /// card's semantics; kept for the square widget).
  final String Function(int score) squareSemantic;
}

/// Square, shareable score card (A5.5). Holds no answer: the total and the
/// colored squares of the 5 year and 5 location scores only. The card is
/// painted inside a [RepaintBoundary] with [boundaryKey], so the screen can
/// turn it into a PNG.
class ScoreCard extends StatelessWidget {
  const ScoreCard({
    super.key,
    required this.labels,
    required this.yearScores,
    required this.locationScores,
    this.boundaryKey,
  });

  static const double _labelWidth = 48;
  static const double _squareGap = 6;

  final ScoreCardLabels labels;
  final List<int> yearScores;
  final List<int> locationScores;
  final GlobalKey? boundaryKey;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: labels.semanticLabel,
      excludeSemantics: true,
      child: RepaintBoundary(
        key: boundaryKey,
        child: AspectRatio(
          aspectRatio: 1,
          child: Container(
            padding: const EdgeInsets.all(AppSpacing.s32),
            decoration: BoxDecoration(
              color: AppColors.surfaceRaised,
              borderRadius: BorderRadius.circular(AppRadius.r18),
              border: Border.all(
                width: AppSizes.borderWidth,
                color: AppColors.borderStrong,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: BrandLogo(),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.s12),
                    Expanded(
                      child: Text(
                        labels.dateText,
                        textAlign: TextAlign.end,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.label.copyWith(
                          fontWeight: FontWeight.w400,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        labels.totalText,
                        maxLines: 1,
                        style: AppTextStyles.yearDisplay.copyWith(
                          color: AppColors.accentLight,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.s6),
                    Text(
                      labels.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.label.copyWith(
                        fontWeight: FontWeight.w400,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _row(labels.yearLabel, yearScores),
                    const SizedBox(height: AppSpacing.s10),
                    _row(labels.locationLabel, locationScores),
                  ],
                ),
                Text(
                  labels.footer,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.labelSmall.copyWith(
                    fontWeight: FontWeight.w400,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(String label, List<int> scores) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: _labelWidth,
            child: Text(
              label,
              maxLines: 1,
              style: AppTextStyles.caption.copyWith(color: AppColors.textMuted),
            ),
          ),
          for (var i = 0; i < scores.length; i++) ...[
            if (i > 0) const SizedBox(width: _squareGap),
            ScoreSquare(
              score: scores[i],
              size: 40,
              semanticLabel: labels.squareSemantic(scores[i]),
            ),
          ],
        ],
      ),
    );
  }
}
