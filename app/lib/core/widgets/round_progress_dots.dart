import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_opacity.dart';
import '../theme/app_spacing.dart';

/// Shows [total] dots; rounds before [current] are done, [current] is the
/// active round (1-based), the rest are upcoming.
class RoundProgressDots extends StatelessWidget {
  const RoundProgressDots({
    super.key,
    required this.total,
    required this.current,
    required this.semanticLabel,
  });

  static const double _dot = 8;
  static const double _halo = 3;

  final int total;
  final int current;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: semanticLabel,
      value: '$current/$total',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 1; i <= total; i++) ...[
            if (i > 1) const SizedBox(width: AppSpacing.s4),
            _dotFor(i),
          ],
        ],
      ),
    );
  }

  Widget _dotFor(int round) {
    final isCurrent = round == current;
    final isDone = round < current;
    return Container(
      key: ValueKey(
        'dot-$round-${isCurrent ? 'current' : (isDone ? 'done' : 'upcoming')}',
      ),
      width: _dot,
      height: _dot,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: (isDone || isCurrent) ? AppColors.accent : AppColors.inactive,
        boxShadow: isCurrent
            ? [
                BoxShadow(
                  color: AppColors.accent.withValues(alpha: AppOpacity.halo),
                  spreadRadius: _halo,
                ),
              ]
            : null,
      ),
    );
  }
}
