import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_page_theme.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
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

/// "Results by era" bars (A7.3, A12.4b): 0-10.000 per frame on one line each,
/// a dash without data. The rows share the given height.
class EraBars extends StatelessWidget {
  const EraBars({
    super.key,
    required this.entries,
    this.max = 10000,
    this.spread = false,
  });

  final List<EraBarEntry> entries;
  final int max;

  /// true: the rows take the whole height of the parent.
  final bool spread;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final e in entries) spread ? Expanded(child: _row(e)) : _row(e),
    ],
  );

  Widget _row(EraBarEntry e) {
    final style = AppPageText.body(16, weight: FontWeight.w700, height: 1.2);
    return Semantics(
      container: true,
      label: '${e.label}: ${e.valueText}',
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: AppPageSizes.profileEraRow,
        ),
        child: Row(
          children: [
            SizedBox(
              width: AppPageSizes.profileEraName,
              child: Text(e.label, style: style),
            ),
            const SizedBox(width: AppSpacing.s10),
            Expanded(
              child: Container(
                height: AppPageSizes.profileBar,
                alignment: Alignment.centerLeft,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: FractionallySizedBox(
                  widthFactor: ScoreBar.ratio(e.value ?? 0, max),
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.dock,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(
              width: AppPageSizes.profileEraScore + AppSpacing.s8,
              child: Text(
                e.valueText,
                textAlign: TextAlign.end,
                maxLines: 1,
                style: style.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
