import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'app_card.dart';

/// Card of the Free Play setup: Barlow Condensed title, a muted hint beside it (it
/// drops under the title when there is no room) and the choice controls.
class PlayFilterCard extends StatelessWidget {
  const PlayFilterCard({
    super.key,
    required this.title,
    required this.child,
    this.hint,
    this.dense = false,
  });

  /// Tighter padding for short windows.
  final bool dense;

  final String title;
  final String? hint;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      radius: AppRadius.card,
      padding: EdgeInsets.all(dense ? AppSpacing.s20 : AppSpacing.s24),
      child: Semantics(
        container: true,
        label: title,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PlayCardHeading(title: title, hint: hint),
            SizedBox(height: dense ? AppSpacing.s12 : AppSpacing.s14),
            child,
          ],
        ),
      ),
    );
  }
}

/// Title (Barlow Condensed) with the muted hint; wraps when narrow.
class PlayCardHeading extends StatelessWidget {
  const PlayCardHeading({super.key, required this.title, this.hint});

  final String title;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.end,
      spacing: AppSpacing.s16,
      runSpacing: AppSpacing.s4,
      children: [
        Text(title, style: AppTextStyles.title2),
        if (hint != null)
          Text(
            hint!,
            style: AppTextStyles.bodySmall.copyWith(color: AppColors.textMuted),
          ),
      ],
    );
  }
}
