import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';

/// Five round boxes (A12.2): played rounds [AppColors.roundDone], the current
/// round [AppColors.accent], the rest raised and muted. One Semantics label.
class RoundBoxes extends StatelessWidget {
  const RoundBoxes({
    super.key,
    required this.current,
    required this.total,
    required this.semanticLabel,
    this.phone = false,
    this.allDone = false,
  });

  /// 1-based current round.
  final int current;
  final int total;
  final String semanticLabel;
  final bool phone;

  /// The current round is finished too (result view).
  final bool allDone;

  @override
  Widget build(BuildContext context) {
    final w = phone ? AppSizes.roundBoxPhoneWidth : AppSizes.roundBoxWidth;
    final h = phone ? AppSizes.roundBoxPhoneHeight : AppSizes.roundBoxHeight;
    final style = phone ? AppTextStyles.roundBoxPhone : AppTextStyles.roundBox;
    final boxes = <Widget>[];
    for (var i = 1; i <= total; i++) {
      if (i > 1) {
        boxes.add(SizedBox(width: phone ? AppSpacing.s4 : AppSpacing.s6));
      }
      final done = i < current || (allDone && i == current);
      final isCurrent = i == current && !allDone;
      final (bg, fg) = done
          ? (AppColors.roundDone, AppColors.textPrimary)
          : isCurrent
          ? (AppColors.accent, AppColors.onAccent)
          : (AppColors.surfaceRaised, AppColors.textSecondary);
      boxes.add(
        Container(
          key: ValueKey('round-box-$i'),
          width: w,
          height: h,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(
              phone ? AppRadius.flapSmall : AppRadius.small,
            ),
          ),
          child: Text('$i', style: style.copyWith(color: fg)),
        ),
      );
    }
    return Semantics(
      label: semanticLabel,
      container: true,
      child: ExcludeSemantics(
        child: Row(mainAxisSize: MainAxisSize.min, children: boxes),
      ),
    );
  }
}
