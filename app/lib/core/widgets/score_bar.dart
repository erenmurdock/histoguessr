import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';

class ScoreBar extends StatelessWidget {
  const ScoreBar({
    super.key,
    required this.value,
    required this.semanticLabel,
    this.max = 5000,
    this.height = 8,
  });

  final num value;
  final num max;

  /// 8 by default; 6 is also used by the design.
  final double height;
  final String semanticLabel;

  /// Fill ratio clamped to 0–1; a non-positive [max] gives 0.
  static double ratio(num value, num max) {
    if (max <= 0) return 0;
    return (value / max).clamp(0.0, 1.0).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final r = ratio(value, max);
    return Semantics(
      container: true,
      label: semanticLabel,
      value: '${value.round()}/${max.round()}',
      excludeSemantics: true,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: AppColors.border,
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: r,
          heightFactor: 1,
          child: DecoratedBox(
            key: const ValueKey('score-bar-fill'),
            decoration: BoxDecoration(
              color: AppColors.accentText,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
          ),
        ),
      ),
    );
  }
}
