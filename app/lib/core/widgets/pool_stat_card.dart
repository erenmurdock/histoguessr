import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'app_card.dart';

/// One counter above the admin image list (A8.2b): small label, big number
/// (Barlow Condensed) with an optional smaller [suffix] ("/ 300") and an optional
/// [progress] bar (6 px, fully rounded). The [highlighted] card is the pool
/// target; the others are plain cards. A null [value] shows a dash (loading
/// or failed read).
class PoolStatCard extends StatelessWidget {
  const PoolStatCard({
    super.key,
    required this.label,
    required this.value,
    this.suffix,
    this.progress,
    this.highlighted = false,
  });

  final String label;
  final String? value;
  final String? suffix;

  /// 0..1; null = no bar.
  final double? progress;
  final bool highlighted;

  static const String _noValue = '–';

  @override
  Widget build(BuildContext context) {
    final shown = value ?? _noValue;
    return Semantics(
      container: true,
      label: '$label: $shown${suffix == null ? '' : ' $suffix'}',
      excludeSemantics: true,
      child: AppCard(
        variant: highlighted
            ? AppCardVariant.highlight
            : AppCardVariant.standard,
        padding: const EdgeInsets.all(AppSpacing.s16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.labelSmall.copyWith(
                color: AppColors.textMuted,
              ),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Flexible(
                  child: Text(
                    shown,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.adminStatValue,
                  ),
                ),
                if (suffix != null) ...[
                  const SizedBox(width: AppSpacing.s6),
                  Flexible(
                    child: Text(
                      suffix!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.adminStatSuffix,
                    ),
                  ),
                ],
              ],
            ),
            if (progress != null) ...[
              const SizedBox(height: AppSpacing.s10),
              _ProgressBar(fraction: progress!),
            ],
          ],
        ),
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.fraction});

  final double fraction;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: SizedBox(
        height: AppSizes.adminStatProgressHeight,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: AppColors.border),
            Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: fraction.clamp(0.0, 1.0).toDouble(),
                heightFactor: 1,
                child: const ColoredBox(color: AppColors.accentText),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
