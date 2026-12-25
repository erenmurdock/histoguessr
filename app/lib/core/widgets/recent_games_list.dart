import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_page_theme.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import 'interactive_surface.dart';

/// One finished game in [RecentGamesList].
class RecentGameEntry {
  const RecentGameEntry({
    required this.title,
    required this.date,
    required this.score,
    required this.onTap,
  });

  final String title;
  final String date;

  /// Formatted total score.
  final String score;
  final VoidCallback onTap;
}

/// "Recent games" list (A7.3, A12.4b): what was played, date, score; each
/// row opens the game result.
class RecentGamesList extends StatelessWidget {
  const RecentGamesList({
    super.key,
    required this.entries,
    required this.openLabel,
    this.spread = false,
  });

  /// true: the rows take the whole height of the parent.
  final bool spread;

  final List<RecentGameEntry> entries;

  /// Semantics prefix for the row action ("Open the game result").
  final String openLabel;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < entries.length; i++) ...[
          // One above every row: the first closes the title.
          const Divider(
            height: AppSizes.borderWidth,
            thickness: AppSizes.borderWidth,
            color: AppColors.border,
          ),
          if (spread)
            Expanded(
              child: _Row(entry: entries[i], openLabel: openLabel, fill: true),
            )
          else
            _Row(entry: entries[i], openLabel: openLabel),
        ],
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.entry, required this.openLabel, this.fill = false});

  final bool fill;

  final RecentGameEntry entry;
  final String openLabel;

  @override
  Widget build(BuildContext context) {
    return InteractiveSurface(
      semanticLabel:
          '$openLabel: ${entry.title}, ${entry.date}, ${entry.score}',
      onTap: entry.onTap,
      radius: AppRadius.small,
      fill: fill,
      builder: (context, hovered) => Container(
        constraints: const BoxConstraints(
          minHeight: AppPageSizes.profileRecentRow,
        ),
        color: hovered ? AppColors.surfaceRaised : null,
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppPageText.body(
                      16,
                      weight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                  Text(
                    entry.date,
                    style: AppPageText.body(14, color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.s12),
            Text(entry.score, style: AppPageText.display(28)),
          ],
        ),
      ),
    );
  }
}
