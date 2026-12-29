import 'dart:math' as math;
import 'dart:ui';

import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import 'map_fit.dart';

/// Size of a pin image (tip at the bottom centre), as `buildPinPng` draws it.
const double resultPinWidth = 32;

/// Parts of the result map that captions must keep clear of, given from the
/// map box's corners and bottom edge: the enlarge button (top left), the
/// zoom buttons (top right) and the attribution line (bottom).
class MapReservedAreas {
  const MapReservedAreas({
    this.topLeft = Size.zero,
    this.topRight = Size.zero,
    this.bottomLeft = Size.zero,
    this.bottomRight = Size.zero,
    this.bottom = 0,
    this.attribution = false,
  });

  /// The attribution label stands at the bottom left: pins keep off it
  /// (A12.4b, `fitResultCamera`).
  final bool attribution;

  /// Where the attribution label is in a map of [map] size.
  Rect? attributionIn(Size map) {
    if (!attribution) return null;
    final room = map.width - 2 * AppSpacing.s8;
    final oneLine = room >= AppSizes.mapAttributionWidth;
    final height = oneLine
        ? AppSizes.mapAttributionLine
        : AppSizes.mapAttributionReserve;
    return Rect.fromLTWH(
      AppSpacing.s8,
      map.height - height,
      math.min(room, AppSizes.mapAttributionWidth),
      height,
    );
  }

  final Size topLeft;
  final Size topRight;

  /// Cards over the bottom corners (A13.6, the room's result).
  final Size bottomLeft;
  final Size bottomRight;
  final double bottom;

  /// The result map's buttons as `WhereMapBox` places them (inset
  /// [AppSpacing.s8], 44 px touch areas, the zoom column two buttons high)
  /// plus [AppSpacing.s4] air, and the attribution line.
  static const result = MapReservedAreas(
    topLeft: Size(_corner, _corner),
    topRight: Size(
      _corner,
      AppSpacing.s8 +
          2 * AppSizes.minTouchTarget +
          AppSpacing.s8 +
          AppSpacing.s4,
    ),
    bottom: AppSizes.mapAttributionReserve,
    attribution: true,
  );

  /// The small desktop result map (A12.3): no +/- column, only the enlarge
  /// button and the attribution.
  static const resultNoZoom = MapReservedAreas(
    topLeft: Size(_corner, _corner),
    bottom: AppSizes.mapAttributionReserve,
    attribution: true,
  );

  /// The phone's result map (A12.4b): no buttons at all.
  static const resultPhone = MapReservedAreas(
    bottom: AppSizes.mapAttributionReserve,
    attribution: true,
  );

  static const double _corner =
      AppSpacing.s8 + AppSizes.minTouchTarget + AppSpacing.s4;

  /// The areas as rectangles in a map of [map] size.
  List<Rect> rectsIn(Size map) => [
    if (!topLeft.isEmpty) Rect.fromLTWH(0, 0, topLeft.width, topLeft.height),
    if (!topRight.isEmpty)
      Rect.fromLTWH(
        map.width - topRight.width,
        0,
        topRight.width,
        topRight.height,
      ),
    if (!bottomLeft.isEmpty)
      Rect.fromLTWH(
        0,
        map.height - bottomLeft.height,
        bottomLeft.width,
        bottomLeft.height,
      ),
    if (!bottomRight.isEmpty)
      Rect.fromLTWH(
        map.width - bottomRight.width,
        map.height - bottomRight.height,
        bottomRight.width,
        bottomRight.height,
      ),
    if (bottom > 0) Rect.fromLTWH(0, map.height - bottom, map.width, bottom),
  ];
}

/// Where a caption sits relative to its anchor (a pin's tip, or the line's
/// midpoint for the distance pill, where [CaptionSide.centre] is the line).
enum CaptionSide { above, below, right, left, centre }

class CaptionPlacement {
  const CaptionPlacement(this.rect, this.side);

  final Rect rect;
  final CaptionSide side;

  /// Offset of the caption's centre from [anchor] (MapLibre `icon-offset`
  /// with `icon-anchor: center`).
  Offset offsetFrom(Offset anchor) => rect.center - anchor;
}

class ResultCaptionLayout {
  const ResultCaptionLayout({
    this.guess,
    this.correct,
    this.distance,
    required this.clean,
  });

  final CaptionPlacement? guess;
  final CaptionPlacement? correct;
  final CaptionPlacement? distance;

  /// No caption touches another caption, a pin, a reserved area or leaves
  /// the map.
  final bool clean;

  List<Rect> get rects => [
    if (guess != null) guess!.rect,
    if (correct != null) correct!.rect,
    if (distance != null) distance!.rect,
  ];
}

/// The area a pin image covers, its tip at [tip].
Rect resultPinRect(Offset tip) => Rect.fromLTWH(
  tip.dx - resultPinWidth / 2,
  tip.dy - resultPinHeight,
  resultPinWidth,
  resultPinHeight,
);

/// Space kept between captions, pins and reserved areas.
const double captionClearance = 4;

Rect _clampInto(Rect r, Size map) => Rect.fromLTWH(
  r.left.clamp(0.0, math.max(0.0, map.width - r.width)).toDouble(),
  r.top.clamp(0.0, math.max(0.0, map.height - r.height)).toDouble(),
  r.width,
  r.height,
);

/// A pin caption's places, most wanted first: above, below, right, left of
/// the pin; on each side centred, then flush with either edge of the pin.
/// Above/below slide inside the map sideways, right/left up and down. Last,
/// above and below the box around both pins ([pins]), for pins so close
/// that the other pin is in the way, and one row further out still.
List<CaptionPlacement> _pinCandidates(Offset tip, Size s, Size map, Rect pins) {
  const gap = resultCaptionGap;
  const half = resultPinWidth / 2;
  final top = tip.dy - resultPinHeight;
  double slideX(double left) =>
      left.clamp(0.0, math.max(0.0, map.width - s.width)).toDouble();
  double slideY(double t) =>
      t.clamp(0.0, math.max(0.0, map.height - s.height)).toDouble();
  final xs = [tip.dx - s.width / 2, tip.dx - half, tip.dx + half - s.width];
  final ys = [
    tip.dy - resultPinHeight / 2 - s.height / 2,
    top,
    tip.dy - s.height,
  ];
  return [
    for (final x in xs)
      CaptionPlacement(
        Rect.fromLTWH(slideX(x), top - gap - s.height, s.width, s.height),
        CaptionSide.above,
      ),
    for (final x in xs)
      CaptionPlacement(
        Rect.fromLTWH(slideX(x), tip.dy + gap, s.width, s.height),
        CaptionSide.below,
      ),
    for (final y in ys)
      CaptionPlacement(
        Rect.fromLTWH(tip.dx + half + gap, slideY(y), s.width, s.height),
        CaptionSide.right,
      ),
    for (final y in ys)
      CaptionPlacement(
        Rect.fromLTWH(
          tip.dx - half - gap - s.width,
          slideY(y),
          s.width,
          s.height,
        ),
        CaptionSide.left,
      ),
    for (final x in xs)
      CaptionPlacement(
        Rect.fromLTWH(slideX(x), pins.top - gap - s.height, s.width, s.height),
        CaptionSide.above,
      ),
    for (final x in xs)
      CaptionPlacement(
        Rect.fromLTWH(slideX(x), pins.bottom + gap, s.width, s.height),
        CaptionSide.below,
      ),
    // Stacked over or under the other caption, on a small, crowded map.
    for (final x in xs)
      CaptionPlacement(
        Rect.fromLTWH(
          slideX(x),
          pins.top - 2 * (gap + s.height),
          s.width,
          s.height,
        ),
        CaptionSide.above,
      ),
    for (final x in xs)
      CaptionPlacement(
        Rect.fromLTWH(
          slideX(x),
          pins.bottom + 2 * gap + s.height,
          s.width,
          s.height,
        ),
        CaptionSide.below,
      ),
  ];
}

/// The distance pill's places, most wanted first: on the line's midpoint,
/// then just beside it, then clear of both pins (outside the box around
/// them, one row further if the pins' captions sit there), all kept inside
/// the map.
List<CaptionPlacement> _distanceCandidates(
  Offset mid,
  Size s,
  Size map,
  List<Rect> pins,
) {
  const gap = resultCaptionGap;
  final box = pins.isEmpty
      ? Rect.fromCenter(center: mid, width: 0, height: 0)
      : pins.reduce((a, b) => a.expandToInclude(b));
  Rect at(double left, double top) =>
      _clampInto(Rect.fromLTWH(left, top, s.width, s.height), map);
  return [
    CaptionPlacement(
      at(mid.dx - s.width / 2, mid.dy - s.height / 2),
      CaptionSide.centre,
    ),
    CaptionPlacement(
      at(mid.dx - s.width / 2, mid.dy - gap - s.height),
      CaptionSide.above,
    ),
    CaptionPlacement(at(mid.dx - s.width / 2, mid.dy + gap), CaptionSide.below),
    CaptionPlacement(
      at(mid.dx + gap, mid.dy - s.height / 2),
      CaptionSide.right,
    ),
    CaptionPlacement(
      at(mid.dx - gap - s.width, mid.dy - s.height / 2),
      CaptionSide.left,
    ),
    CaptionPlacement(
      at(mid.dx - s.width / 2, box.top - gap - s.height),
      CaptionSide.above,
    ),
    CaptionPlacement(
      at(mid.dx - s.width / 2, box.bottom + gap),
      CaptionSide.below,
    ),
    CaptionPlacement(
      at(box.right + gap, mid.dy - s.height / 2),
      CaptionSide.right,
    ),
    CaptionPlacement(
      at(box.left - gap - s.width, mid.dy - s.height / 2),
      CaptionSide.left,
    ),
    // One row further out, over or under the pins' own captions.
    CaptionPlacement(
      at(mid.dx - s.width / 2, box.top - 2 * (gap + s.height)),
      CaptionSide.above,
    ),
    CaptionPlacement(
      at(mid.dx - s.width / 2, box.bottom + 2 * gap + s.height),
      CaptionSide.below,
    ),
  ];
}

double _area(Rect a, Rect b) {
  final i = a.intersect(b);
  return i.width > 0 && i.height > 0 ? i.width * i.height : 0;
}

double _outside(Rect r, Size map) =>
    r.width * r.height - _area(r, Offset.zero & map);

/// Places the result map's captions (A12.2): the guess and answer captions
/// next to their pins (above first, then below, right, left) and the
/// distance pill on the line's midpoint (else beside it, else clear of both
/// pins), so that no caption overlaps another caption, either pin, a
/// [reserved] area (map buttons and attribution, which carry their own
/// margin) or leaves the map. Captions keep [captionClearance] from pins and
/// from each other. All positions are in map pixels; pins are given by their
/// tips. Of all clean arrangements the one closest to the default wins (the
/// answer caption first, then the guess's, then the pill); when none is
/// clean, the one with the least overlap.
ResultCaptionLayout placeResultCaptions({
  required Size map,
  Offset? guessPin,
  Size? guessCaption,
  Offset? correctPin,
  Size? correctCaption,
  Offset? distanceAt,
  Size? distanceCaption,
  List<Rect> reserved = const [],
}) {
  final pins = [
    if (guessPin != null) resultPinRect(guessPin),
    if (correctPin != null) resultPinRect(correctPin),
  ];
  final pinBox = pins.isEmpty
      ? Rect.zero
      : pins.reduce((a, b) => a.expandToInclude(b));
  final List<CaptionPlacement?> guessOptions =
      guessPin == null || guessCaption == null
      ? const [null]
      : _pinCandidates(guessPin, guessCaption, map, pinBox);
  final List<CaptionPlacement?> correctOptions =
      correctPin == null || correctCaption == null
      ? const [null]
      : _pinCandidates(correctPin, correctCaption, map, pinBox);
  final List<CaptionPlacement?> distanceOptions =
      distanceAt == null || distanceCaption == null
      ? const [null]
      : _distanceCandidates(distanceAt, distanceCaption, map, pins);

  // What one caption costs on its own (map edge, pins, reserved areas).
  double alone(CaptionPlacement? p) {
    if (p == null) return 0;
    final grown = p.rect.inflate(captionClearance / 2);
    var total = _outside(p.rect, map);
    for (final pin in pins) {
      total += _area(grown, pin);
    }
    for (final area in reserved) {
      total += _area(p.rect, area);
    }
    return total;
  }

  double between(CaptionPlacement? a, CaptionPlacement? b) =>
      a == null || b == null
      ? 0
      : _area(a.rect.inflate(captionClearance / 2), b.rect);

  final guessCost = [for (final g in guessOptions) alone(g)];
  final correctCost = [for (final c in correctOptions) alone(c)];
  final distanceCost = [for (final d in distanceOptions) alone(d)];

  ResultCaptionLayout? best;
  var bestClash = double.infinity;
  var bestRank = 1 << 30;
  for (var ci = 0; ci < correctOptions.length; ci++) {
    final c = correctOptions[ci];
    for (var gi = 0; gi < guessOptions.length; gi++) {
      final g = guessOptions[gi];
      final cg = correctCost[ci] + guessCost[gi] + between(c, g);
      if (cg > bestClash + 1e-6) continue;
      for (var di = 0; di < distanceOptions.length; di++) {
        final d = distanceOptions[di];
        final total = cg + distanceCost[di] + between(c, d) + between(g, d);
        final rank = (ci * 100 + gi) * 100 + di;
        final better =
            total < bestClash - 1e-6 ||
            ((total - bestClash).abs() <= 1e-6 && rank < bestRank);
        if (better) {
          bestClash = total;
          bestRank = rank;
          best = ResultCaptionLayout(
            guess: g,
            correct: c,
            distance: d,
            clean: total <= 1e-6,
          );
        }
      }
    }
  }
  return best!;
}
