import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';

/// Opacity of the "+945" badge at [t] (0..1 of [AppMotion.gainBadge]): in,
/// held, out.
double gainBadgeOpacity(double t) {
  final x = t.clamp(0.0, 1.0);
  const inEnd = AppMotion.gainBadgeInShare;
  const outStart = 1 - AppMotion.gainBadgeOutShare;
  if (x < inEnd) return x / inEnd;
  if (x > outStart) return (1 - x) / AppMotion.gainBadgeOutShare;
  return 1;
}

/// "+945" beside the total score after a round (A12.3): rises in, stays a
/// moment, fades out, then calls [onDone]. Decorative: the total itself
/// carries the score for screen readers.
class ScoreGainBadge extends StatefulWidget {
  const ScoreGainBadge({super.key, required this.text, required this.onDone});

  final String text;
  final VoidCallback onDone;

  @override
  State<ScoreGainBadge> createState() => _ScoreGainBadgeState();
}

class _ScoreGainBadgeState extends State<ScoreGainBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _life = AnimationController(
    vsync: this,
    duration: AppMotion.gainBadge,
  );

  @override
  void initState() {
    super.initState();
    _life.forward().whenCompleteOrCancel(() {
      if (mounted && _life.isCompleted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final badge = DecoratedBox(
      key: const ValueKey('score-gain-badge'),
      decoration: BoxDecoration(
        color: AppColors.accent,
        borderRadius: BorderRadius.circular(AppRadius.small),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s8,
          vertical: AppSpacing.s4,
        ),
        child: Text(
          widget.text,
          style: AppTextStyles.sideValue.copyWith(color: AppColors.onAccent),
          maxLines: 1,
        ),
      ),
    );
    return IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _life,
            child: badge,
            builder: (context, child) {
              final t = _life.value;
              final rise = t < AppMotion.gainBadgeInShare
                  ? (1 - t / AppMotion.gainBadgeInShare) * AppMotion.cardsInRise
                  : 0.0;
              return Opacity(
                opacity: gainBadgeOpacity(t),
                child: Transform.translate(
                  offset: Offset(0, rise),
                  child: child,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
