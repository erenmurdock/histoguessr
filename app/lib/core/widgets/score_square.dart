import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';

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
