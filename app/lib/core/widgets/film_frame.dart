import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';

/// Left edges of the perforation holes along a strip of [width] px: whole
/// holes only, the first at x = 0 and the last ending exactly at [width].
/// Holes start every [AppSizes.filmHolePitch] px; the pitch stretches a
/// little so no half hole is left at the right end.
/// [phase] (px) slides the row for the film transition (A12.3); then holes
/// may be cut at the two ends, as on a moving strip.
List<double> filmHolePositions(double width, {double phase = 0}) {
  const hole = AppSizes.filmHoleWidth;
  const step = AppSizes.filmHolePitch;
  if (width < hole) return const [];
  final count = math.max(1, ((width - hole) / step).floor() + 1);
  final pitch = count == 1 ? 0.0 : (width - hole) / (count - 1);
  if (phase == 0 || pitch == 0) {
    return [for (var i = 0; i < count; i++) i * pitch];
  }
  final shift = phase % pitch;
  return [
    for (var i = -1; i < count; i++)
      if (i * pitch + shift < width && i * pitch + shift + hole > 0)
        i * pitch + shift,
  ];
}

/// A film frame (A12.2): one row of perforation holes above and below
/// [child], from the strip's left end to its right end. Decorative only:
/// the holes are outside the Semantics tree. Without [perforations] (low
/// windows) the rows go and [child] gets their room.
///
/// [phase] slides both rows sideways (A12.3 moves the strip by animating
/// it); [childPadding] places the photo inside the strip.
class FilmFrame extends StatelessWidget {
  const FilmFrame({
    super.key,
    required this.child,
    this.perforations = true,
    this.phase = 0,
    this.childPadding = EdgeInsets.zero,
  });

  final Widget child;
  final bool perforations;
  final double phase;

  /// Padding of [child] inside the strip (under / above the hole rows).
  final EdgeInsets childPadding;

  /// Height of one hole row with its margins.
  static const double rowHeight =
      AppSizes.filmRowInset + AppSizes.filmHoleHeight + AppSizes.filmRowInset;

  @override
  Widget build(BuildContext context) {
    final row = perforations ? rowHeight : 0.0;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (perforations)
          Positioned.fill(
            child: ExcludeSemantics(
              child: IgnorePointer(
                child: CustomPaint(
                  key: const ValueKey('film-perforations'),
                  painter: FilmPerforationPainter(phase: phase),
                ),
              ),
            ),
          ),
        Padding(
          padding: childPadding.add(EdgeInsets.only(top: row, bottom: row)),
          child: child,
        ),
      ],
    );
  }
}

/// Paints the two hole rows of a [FilmFrame] (`background` coloured holes,
/// radius [AppRadius.flapSmall]).
class FilmPerforationPainter extends CustomPainter {
  const FilmPerforationPainter({this.phase = 0});

  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = AppColors.background;
    const radius = Radius.circular(AppRadius.flapSmall);
    const top = AppSizes.filmRowInset;
    final bottom =
        size.height - AppSizes.filmRowInset - AppSizes.filmHoleHeight;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (final x in filmHolePositions(size.width, phase: phase)) {
      for (final y in [top, bottom]) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              x,
              y,
              AppSizes.filmHoleWidth,
              AppSizes.filmHoleHeight,
            ),
            radius,
          ),
          paint,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(FilmPerforationPainter oldDelegate) =>
      oldDelegate.phase != phase;
}
