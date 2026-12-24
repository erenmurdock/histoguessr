import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// The four tour steps (A11.0b), in order. Each points at one real widget of
/// the guess screen.
enum TourTarget { photo, map, year, submit }

const List<TourTarget> tourTargets = TourTarget.values;

/// A step as the overlay shows it: [target] is the widget to highlight (its
/// key may have no usable render box, then the card sits in the middle).
class TourStep {
  const TourStep({
    required this.target,
    required this.title,
    required this.body,
  });

  final GlobalKey target;
  final String title;
  final String body;
}

/// Rectangle (in the overlay's own coordinates) of [key]'s widget, or null
/// when it cannot be highlighted: no render box yet, empty, hidden by an
/// [Offstage] (inactive mobile tab), or outside the viewport.
Rect? tourTargetRect(GlobalKey key, RenderBox overlay) {
  final context = key.currentContext;
  if (context == null || !context.mounted) return null;
  var hidden = false;
  context.visitAncestorElements((element) {
    final w = element.widget;
    if (w is Offstage && w.offstage) {
      hidden = true;
      return false;
    }
    return true;
  });
  if (hidden) return null;
  final box = context.findRenderObject();
  if (box is! RenderBox || !box.attached || !box.hasSize) return null;
  if (box.size.isEmpty) return null;
  final topLeft = overlay.globalToLocal(box.localToGlobal(Offset.zero));
  final rect = topLeft & box.size;
  final view = Offset.zero & overlay.size;
  if (!rect.overlaps(view)) return null;
  return rect.intersect(view);
}

/// Where the tour card goes (A12.2): below [target] when it fits, else
/// above, else to its right, else to its left: never over the target. A
/// target too big for any of them (the full-width photo) gets the card
/// inside its bottom edge, centred (on the desktop: just above the dock).
/// No target: centred in the window. Always inside [margin] of every window
/// edge.
Offset tourCardOffset({
  required Size viewport,
  required Size card,
  required Rect? target,
  double gap = 16,
  double margin = 16,
}) {
  double clampX(double x) =>
      x.clamp(margin, math.max(margin, viewport.width - card.width - margin));
  double clampY(double y) =>
      y.clamp(margin, math.max(margin, viewport.height - card.height - margin));
  final centred = Offset(
    clampX((viewport.width - card.width) / 2),
    clampY((viewport.height - card.height) / 2),
  );
  if (target == null) return centred;
  final x = clampX(target.center.dx - card.width / 2);
  final below = target.bottom + gap;
  if (below + card.height <= viewport.height - margin) return Offset(x, below);
  final above = target.top - gap - card.height;
  if (above >= margin) return Offset(x, above);
  final y = clampY(target.center.dy - card.height / 2);
  final right = target.right + gap;
  if (right + card.width <= viewport.width - margin) return Offset(right, y);
  final left = target.left - gap - card.width;
  if (left >= margin) return Offset(left, y);
  return Offset(x, clampY(target.bottom - gap - card.height));
}
