import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'score_bar.dart';

/// One row of [EraBars]: the era name and its average round score (null =
/// no completed round in that era yet).
class EraBarEntry {
  const EraBarEntry({
    required this.label,
    required this.value,
    required this.valueText,
  });

  final String label;
  final int? value;

  /// Formatted score, or the "no data" dash.
  final String valueText;
}

/// "Results by era" bars (A7.3): 0-10.000 per round, a dash without data.
class EraBars extends StatelessWidget {
  const EraBars({super.key, required this.entries, this.max = 10000});

  final List<EraBarEntry> entries;
  final int max;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < entries.length; i++) ...[
          if (i > 0) const SizedBox(height: AppSpacing.s12),
          _row(entries[i]),
        ],
      ],
    );
  }

  Widget _row(EraBarEntry e) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                e.label,
                style: AppTextStyles.label.copyWith(
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            Text(
              e.valueText,
              style: AppTextStyles.label.copyWith(
                color: e.value == null
                    ? AppColors.textMuted
                    : AppColors.textSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.s6),
        ScoreBar(
          value: e.value ?? 0,
          max: max,
          semanticLabel: '${e.label}: ${e.valueText}',
        ),
      ],
    );
  }
}
