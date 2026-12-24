import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../theme/app_motion.dart';
import 'map_fit.dart';

/// Vertical offset (logical px, negative = above) of a falling pin at
/// progress [t] (0..1) of [AppMotion.pinDrop]: it falls from
/// [AppMotion.pinDropHeight] above its point, passes it a little and
/// settles (A12.3).
double pinDropOffset(double t) {
  final p = AppMotion.pinDropCurve.transform(t.clamp(0.0, 1.0));
  return -(1 - p) * AppMotion.pinDropHeight;
}

/// Opacity of a falling pin: in over the first fifth of the fall.
double pinDropOpacity(double t) => (t.clamp(0.0, 1.0) / 0.2).clamp(0.0, 1.0);

/// A pin falling onto [point] (A12.3), drawn by Flutter OVER the map while
/// the map's own symbol stays hidden: the map is never updated per frame.
/// [point] is the pin's tip in the map's coordinates; [image] the same PNG
/// the map draws (32 x 40 logical px, tip at the bottom centre).
class FallingPin extends StatelessWidget {
  const FallingPin({
    super.key,
    required this.point,
    required this.image,
    required this.progress,
  });

  final Offset point;
  final Uint8List image;
  final Animation<double> progress;

  static const double width = 32;

  @override
  Widget build(BuildContext context) {
    final pin = Image.memory(
      image,
      width: width,
      height: resultPinHeight,
      gaplessPlayback: true,
    );
    return Positioned(
      left: point.dx - width / 2,
      top: point.dy - resultPinHeight,
      width: width,
      height: resultPinHeight,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: RepaintBoundary(
            child: AnimatedBuilder(
              animation: progress,
              child: pin,
              builder: (context, child) => Opacity(
                opacity: pinDropOpacity(progress.value),
                child: Transform.translate(
                  offset: Offset(0, pinDropOffset(progress.value)),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
