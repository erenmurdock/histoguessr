import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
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

/// "Recent games" list (A7.3): mode line, date, score; each row opens the
/// game result.
class RecentGamesList extends StatelessWidget {
  const RecentGamesList({
    super.key,
    required this.entries,
    required this.openLabel,
  });

  final List<RecentGameEntry> entries;

  /// Semantics prefix for the row action ("Open the game result").
  final String openLabel;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < entries.length; i++) ...[
          if (i > 0)
            const Divider(
              height: AppSizes.borderWidth,
              thickness: AppSizes.borderWidth,
              color: AppColors.border,
            ),
          _Row(entry: entries[i], openLabel: openLabel),
        ],
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.entry, required this.openLabel});

  final RecentGameEntry entry;
  final String openLabel;

  @override
  Widget build(BuildContext context) {
    return InteractiveSurface(
      semanticLabel:
          '$openLabel: ${entry.title}, ${entry.date}, ${entry.score}',
      onTap: entry.onTap,
      radius: AppRadius.card,
      builder: (context, hovered) => Container(
        padding: const EdgeInsets.symmetric(
          vertical: AppSpacing.s12,
          horizontal: AppSpacing.s8,
        ),
        decoration: BoxDecoration(
          color: hovered ? AppColors.surfaceRaised : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.label.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s4),
                  Text(
                    entry.date,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.s12),
            Text(
              entry.score,
              style: AppTextStyles.label.copyWith(color: AppColors.accentText),
            ),
            const SizedBox(width: AppSpacing.s8),
            const Icon(
              LucideIcons.chevronRight,
              size: AppSizes.icon16,
              color: AppColors.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}
