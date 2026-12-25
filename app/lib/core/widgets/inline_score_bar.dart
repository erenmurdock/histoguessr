import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_page_theme.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import 'score_bar.dart';

/// One-line score bar (A12.4b): label, bar, value. Used by the phone round
/// result, the daily frames and the game-over cards. [onDark]: yellow on
/// navy / film, else navy on white.
class InlineScoreBar extends StatelessWidget {
  const InlineScoreBar({
    super.key,
    required this.label,
    required this.valueText,
    required this.value,
    required this.semanticLabel,
    this.max = 5000,
    this.onDark = false,
    this.labelWidth = 30,
    this.valueWidth = 46,
    this.barHeight = AppPageSizes.overBar,
    this.textSize = 14.5,
    this.fill,
  });

  final String label;
  final String valueText;
  final num value;
  final num max;
  final String semanticLabel;
  final bool onDark;
  final double labelWidth;
  final double valueWidth;
  final double barHeight;
  final double textSize;

  /// Bar fill growing in (A12.3 result sequence).
  final Animation<double>? fill;

  @override
  Widget build(BuildContext context) {
    final style = AppPageText.body(
      textSize,
      weight: FontWeight.w600,
      height: 1.3,
      color: onDark ? AppColors.onDock : AppColors.textPrimary,
    );
    return Semantics(
      container: true,
      label: semanticLabel,
      value: '${value.round()}/${max.round()}',
      excludeSemantics: true,
      child: Row(
        children: [
          SizedBox(
            width: labelWidth,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(label, maxLines: 1, style: style),
            ),
          ),
          const SizedBox(width: AppSpacing.s8),
          Expanded(
            child: Container(
              height: barHeight,
              decoration: BoxDecoration(
                color: onDark ? AppColors.scoreNone : AppColors.border,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: ScoreBar.ratio(value, max),
                heightFactor: 1,
                child: ProgressClip(
                  progress: fill,
                  child: DecoratedBox(
                    key: const ValueKey('inline-score-bar-fill'),
                    decoration: BoxDecoration(
                      color: onDark ? AppColors.accent : AppColors.dock,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.s8),
          SizedBox(
            width: valueWidth,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                valueText,
                maxLines: 1,
                style: style.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
