import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import 'app_card.dart';

/// One profile number (A7.3): small label above a large value. The
/// [highlighted] card (the daily streak) uses the accent card style and
/// colour.
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.label,
    required this.value,
    this.highlighted = false,
  });

  final String label;
  final String value;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: '$label: $value',
      excludeSemantics: true,
      child: AppCard(
        variant: highlighted
            ? AppCardVariant.highlight
            : AppCardVariant.standard,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: AppTextStyles.labelSmall.copyWith(
                color: highlighted ? AppColors.accentText : AppColors.textMuted,
              ),
            ),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.title1.copyWith(
                color: highlighted
                    ? AppColors.accentText
                    : AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
