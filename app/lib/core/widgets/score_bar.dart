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
    this.fill,
  });

  /// Grows the fill from 0 to its value (A12.3 result); paint only.
  final Animation<double>? fill;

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
          child: ProgressClip(
            progress: fill,
            child: DecoratedBox(
              key: const ValueKey('score-bar-fill'),
              decoration: BoxDecoration(
                color: AppColors.accentText,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows the left [progress] share of [child] (null = all of it). A clip
/// only: no layout per frame.
class ProgressClip extends StatelessWidget {
  const ProgressClip({super.key, required this.progress, required this.child});

  final Animation<double>? progress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = progress;
    if (p == null) return child;
    // A full bar paints unclipped (a clip layer changes its edge pixels);
    // the ClipRect itself stays, so the child keeps its element.
    return AnimatedBuilder(
      animation: p,
      child: child,
      builder: (context, child) => ClipRect(
        clipper: _LeftShare(p),
        clipBehavior: p.value >= 1 ? Clip.none : Clip.hardEdge,
        child: child,
      ),
    );
  }
}

class _LeftShare extends CustomClipper<Rect> {
  _LeftShare(this.progress) : super(reclip: progress);

  final Animation<double> progress;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(
    0,
    0,
    size.width * progress.value.clamp(0.0, 1.0),
    size.height,
  );

  @override
  bool shouldReclip(_LeftShare oldClipper) =>
      !identical(oldClipper.progress, progress);
}
