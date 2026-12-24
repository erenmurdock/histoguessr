import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';

class ScoreSquare extends StatelessWidget {
  const ScoreSquare({
    super.key,
    required this.score,
    required this.semanticLabel,
    this.size = 36,
  }) : assert(size == 36 || size == 40, 'size must be 36 or 40');

  final int score;
  final double size;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticLabel,
      excludeSemantics: true,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: AppColors.scoreLevelColor(score),
          borderRadius: BorderRadius.circular(AppRadius.small),
        ),
      ),
    );
  }
}

/// Navy ground the score squares are designed for (A12.1): the square colours
/// read on [AppColors.scoreCardBackground], not on a white card. Text inside
/// uses [AppColors.onDock] / [AppColors.onDockMuted].
class ScoreSquareGround extends StatelessWidget {
  const ScoreSquareGround({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.scoreCardBackground,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s12,
          vertical: AppSpacing.s12,
        ),
        child: child,
      ),
    );
  }
}
