import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'caption_layout.dart';
import 'geo_point.dart';
import 'mercator_line.dart' show unwrapLongitude;
import 'result_camera.dart';

/// Somebody's guess on the result map of a friends' room (A13.6): their
/// avatar over the point and, where there is room, a label beside it.
class PlayerPin {
  const PlayerPin({
    required this.seat,
    required this.point,
    required this.avatarId,
    required this.label,
    this.shortLabel,
    this.isMe = false,
    this.faded = false,
  });

  final int seat;
  final GeoPoint point;
  final int avatarId;

  /// "Defne · 517 km".
  final String label;

  /// "517 km", tried when [label] has no room; null = only [label].
  final String? shortLabel;

  /// Yellow, over the others, and always labelled.
  final bool isMe;

  /// Somebody who left.
  final bool faded;

  @override
  bool operator ==(Object other) =>
      other is PlayerPin &&
      other.seat == seat &&
      other.point == point &&
      other.avatarId == avatarId &&
      other.label == label &&
      other.shortLabel == shortLabel &&
      other.isMe == isMe &&
      other.faded == faded;

  @override
  int get hashCode =>
      Object.hash(seat, point, avatarId, label, shortLabel, isMe, faded);
}

/// Measures of the pins on the shared result map.
class PlayerPinStyle {
  const PlayerPinStyle({
    required this.avatar,
    required this.ring,
    required this.outline,
    required this.pointer,
    required this.pointerWidth,
    required this.correct,
    required this.labelSize,
    required this.correctLabelSize,
  });

  static const desktop = PlayerPinStyle(
    avatar: 50,
    ring: 3,
    outline: 2,
    pointer: 9,
    pointerWidth: 16,
    correct: Size(46, 57.5),
    labelSize: 14,
    correctLabelSize: 17,
  );

  static const phone = PlayerPinStyle(
    avatar: 31,
    ring: 2.5,
    outline: 1.5,
    pointer: 7,
    pointerWidth: 11,
    correct: Size(36, 45),
    labelSize: 13,
    correctLabelSize: 15,
  );

  final double avatar;
  final double ring;
  final double outline;
  final double pointer;
  final double pointerWidth;

  /// The pin of the right place (the shape of `buildPinPng`, 4:5).
  final Size correct;
  final double labelSize;
  final double correctLabelSize;

  double get diameter => avatar + 2 * (ring + outline);

  /// An avatar with its pointer; the tip is at the bottom centre.
  Size get head => Size(diameter, diameter + pointer);
}

/// Everybody's points around [correct] the short way round, so the box
/// around them does not span the world; the right place comes first.
List<GeoPoint> unwrapPoints(GeoPoint? correct, Iterable<GeoPoint> guesses) {
  final reference = correct ?? guesses.firstOrNull;
  if (reference == null) return const [];
  return [
    ?correct,
    for (final p in guesses)
      GeoPoint(p.lat, unwrapLongitude(p.lng, reference.lng)),
  ];
}

/// The camera that shows [correct] and every guess.
ResultCameraView fitPlayerCamera({
  required Size map,
  required GeoPoint? correct,
  required Iterable<GeoPoint> guesses,
  required EdgeInsets padding,
  required PlayerPinStyle style,
  MapReservedAreas? reserved,
  double? maxZoom,
}) {
  final points = unwrapPoints(correct, guesses);
  final pinHeight = math.max(style.head.height, style.correct.height);
  final pinWidth = math.max(style.head.width, style.correct.width);
  ResultCameraView fit(
    EdgeInsets padding, {
    MapReservedAreas? reserved,
    double share = 0.4,
  }) => fitResultCamera(
    map: map,
    bounds: _boundsOf(points),
    padding: padding,
    pins: points,
    reserved: reserved,
    pinHeight: pinHeight,
    pinWidth: pinWidth,
    maxZoom: math.min(maxZoom ?? _closest, _closest),
    singlePointZoom: 6,
    maxPaddingShare: share,
  );
  final camera = fit(padding, reserved: reserved);
  if (reserved == null) return camera;
  final taken = reserved.rectsIn(map);
  bool clear(ResultCameraView view) => points.every((p) {
    final t = projectOnResultCamera(p, view, map);
    final box = Rect.fromLTWH(
      t.dx - pinWidth / 2,
      t.dy - pinHeight,
      pinWidth,
      pinHeight,
    );
    return taken.every((r) => !r.overlaps(box));
  });

  // Keeping off a corner sideways or downwards can cost very different
  // amounts of zoom: every combination, and the closest one wins.
  final top = math.max(reserved.topLeft.height, reserved.topRight.height);
  final low = [
    reserved.bottomLeft.height,
    reserved.bottomRight.height,
    reserved.bottom,
  ].reduce(math.max);
  final left = math.max(reserved.topLeft.width, reserved.bottomLeft.width);
  final right = math.max(reserved.topRight.width, reserved.bottomRight.width);
  final side = pinWidth / 2 + _gap;
  var best = clear(camera) ? camera : null;
  for (final t in [0.0, top]) {
    for (final b in [reserved.bottom, low]) {
      for (final l in [0.0, left]) {
        for (final r in [0.0, right]) {
          final view = fit(
            EdgeInsets.fromLTRB(
              l + side,
              t + pinHeight + _gap,
              r + side,
              b + _gap,
            ),
            share: 0.75,
          );
          if ((best == null || view.zoom > best.zoom + 0.05) && clear(view)) {
            best = view;
          }
        }
      }
    }
  }
  return best ??
      fit(
        EdgeInsets.fromLTRB(side, top + pinHeight + _gap, side, low + _gap),
        share: 0.75,
      );
}

/// Like [MapBounds.around], for longitudes past ±180.
MapBounds _boundsOf(List<GeoPoint> points) => MapBounds(
  south: points.map((p) => p.lat).reduce(math.min),
  west: points.map((p) => p.lng).reduce(math.min),
  north: points.map((p) => p.lat).reduce(math.max),
  east: points.map((p) => p.lng).reduce(math.max),
);

/// Guesses close together still show what country they are in.
const double _closest = 10;

/// Where one avatar goes.
class PlacedHead {
  const PlacedHead({
    required this.seat,
    required this.tip,
    required this.box,
    required this.moved,
  });

  final int seat;

  /// The guessed point on the map.
  final Offset tip;
  final Rect box;

  /// Pushed aside by others: a line leads from [tip] to the avatar, which
  /// has no pointer of its own.
  final bool moved;
}

/// Where one label goes.
class PlacedLabel {
  const PlacedLabel({required this.rect, required this.short});

  final Rect rect;
  final bool short;
}

class PlayerPinLayout {
  const PlayerPinLayout({
    required this.heads,
    required this.labels,
    required this.correctLabel,
  });

  /// By seat.
  final Map<int, PlacedHead> heads;

  /// By seat; somebody without room for a label is missing.
  final Map<int, PlacedLabel> labels;
  final Rect? correctLabel;
}

/// One pin to place: its tip on the screen and the sizes of its labels.
class PinToPlace {
  const PinToPlace({
    required this.seat,
    required this.tip,
    required this.label,
    this.shortLabel,
    this.isMe = false,
  });

  final int seat;
  final Offset tip;
  final Size label;
  final Size? shortLabel;
  final bool isMe;
}

const double _gap = 4;

/// Per pixel between a label and what it names.
const double _farLabel = 20;

/// Two avatars may cover each other this much before one moves.
const double _allowedOverlap = 0.4;

double _shared(Rect a, Rect b) {
  final i = a.intersect(b);
  return i.width > 0 && i.height > 0 ? i.width * i.height : 0;
}

/// The room between two boxes, 0 when they touch.
double _apart(Rect a, Rect b) => math.max(
  0.0,
  math.max(
    math.max(a.left - b.right, b.left - a.right),
    math.max(a.top - b.bottom, b.top - a.bottom),
  ),
);

double _outside(Rect r, Rect map) => r.width * r.height - _shared(r, map);

/// Places the avatars and labels of a round (A13.6). [pins] in order of
/// importance after my own: the closest guess first.
///
/// The right place never moves and is never covered. An avatar stands over
/// its point unless it would cover another one, the right place, a
/// [reserved] corner or the map's edge; then it goes to the nearest free
/// spot on rings around its point. Mine is placed first, so it moves last.
///
/// The label of the right place and mine are always there; the others only
/// where they touch nothing, first whole, then short.
PlayerPinLayout placePlayerPins({
  required Size map,
  required List<PinToPlace> pins,
  required PlayerPinStyle style,
  Offset? correctTip,
  Size? correctLabel,
  List<Rect> reserved = const [],
}) {
  final area = Offset.zero & map;
  final head = style.head;
  final correct = correctTip == null
      ? null
      : Rect.fromLTWH(
          correctTip.dx - style.correct.width / 2,
          correctTip.dy - style.correct.height,
          style.correct.width,
          style.correct.height,
        );
  final ordered = [...pins.where((p) => p.isMe), ...pins.where((p) => !p.isMe)];

  // ---- avatars
  final heads = <int, PlacedHead>{};
  final taken = <Rect>[];
  // Drawn over the map, so an avatar there would be hidden.
  double hidden(Rect r) => [
    _outside(r, area),
    for (final k in reserved) _shared(r, k),
    if (correct != null) _shared(r, correct),
  ].fold(0, (a, b) => a + b);

  for (final pin in ordered) {
    final home = Rect.fromLTWH(
      pin.tip.dx - head.width / 2,
      pin.tip.dy - head.height,
      head.width,
      head.height,
    );
    final size = home.width * home.height;
    if (hidden(home) <= size * 0.15 &&
        taken.every((t) => _shared(home, t) <= size * _allowedOverlap)) {
      heads[pin.seat] = PlacedHead(
        seat: pin.seat,
        tip: pin.tip,
        box: home,
        moved: false,
      );
      taken.add(home);
      continue;
    }
    final d = style.diameter;
    Rect? best;
    var bestCost = double.infinity;
    search:
    for (var ring = 0; ring < 12; ring++) {
      final radius = d * (0.85 + ring * 0.3);
      for (var step = 0; step < 24; step++) {
        // Up first, then alternately to both sides.
        final turn = (step.isOdd ? 1 : -1) * ((step + 1) ~/ 2) * math.pi / 12;
        final centre =
            pin.tip + Offset(math.sin(turn), -math.cos(turn)) * radius;
        final box = Rect.fromCenter(center: centre, width: d, height: d);
        final cost =
            hidden(box) + taken.fold(0.0, (a, t) => a + _shared(box, t));
        if (cost < bestCost - 0.5) {
          bestCost = cost;
          best = box;
          if (cost <= 0.5) break search;
        }
      }
    }
    heads[pin.seat] = PlacedHead(
      seat: pin.seat,
      tip: pin.tip,
      box: best!,
      moved: true,
    );
    taken.add(best);
  }

  // ---- labels
  final used = <Rect>[];
  double clash(Rect r) => [
    _outside(r, area) * 4,
    for (final k in reserved) _shared(r, k) * 2,
    for (final t in taken) _shared(r, t),
    for (final u in used) _shared(r.inflate(_gap / 2), u) * 2,
    if (correct != null) _shared(r, correct) * 2,
  ].fold(0, (a, b) => a + b);

  /// [strict]: only where nobody else's avatar is nearer than [of], so the
  /// label cannot be read as a neighbour's.
  (Rect, double) spot(Rect of, Size s, {bool strict = false}) {
    final options = <Rect>[
      for (final reach in [_gap, _gap + s.height + _gap, 3 * s.height]) ...[
        Rect.fromLTWH(
          of.right + reach,
          of.center.dy - s.height / 2,
          s.width,
          s.height,
        ),
        Rect.fromLTWH(
          of.left - reach - s.width,
          of.center.dy - s.height / 2,
          s.width,
          s.height,
        ),
        for (final x in [
          of.center.dx - s.width / 2,
          of.left,
          of.right - s.width,
        ]) ...[
          Rect.fromLTWH(x, of.bottom + reach, s.width, s.height),
          Rect.fromLTWH(x, of.top - reach - s.height, s.width, s.height),
        ],
      ],
    ];
    var best = options.first;
    var bestCost = double.infinity;
    for (final o in options) {
      if (strict && taken.any((t) => t != of && _apart(o, t) < _apart(o, of))) {
        continue;
      }
      final cost = clash(o);
      if (cost < bestCost - 0.5) {
        best = o;
        bestCost = cost;
        if (cost <= 0.5) break;
      }
    }
    return (best, bestCost);
  }

  Rect inside(Rect r) => Rect.fromLTWH(
    r.left.clamp(0.0, math.max(0.0, map.width - r.width)),
    r.top.clamp(0.0, math.max(0.0, map.height - r.height)),
    r.width,
    r.height,
  );

  /// How bad a label's place is: what it covers, and how far it is from what
  /// it names (a far one seems to belong to a neighbour).
  double badness(Rect label, double cost, Rect of) =>
      cost + _farLabel * math.max(0.0, _apart(label, of) - _gap);

  final labels = <int, PlacedLabel>{};
  Rect? correctAt;

  // The two that are always there: whichever order serves both better.
  final mine = ordered.where((p) => p.isMe).firstOrNull;
  (Rect, double)? right() {
    if (correct == null || correctLabel == null) return null;
    final (at, cost) = spot(correct, correctLabel);
    return (inside(at), badness(at, cost, correct));
  }

  (PlacedLabel, double)? my() {
    if (mine == null) return null;
    final box = heads[mine.seat]!.box;
    final (whole, wholeCost) = spot(box, mine.label);
    final wholeBad = badness(whole, wholeCost, box);
    if (mine.shortLabel case final small?) {
      final (short, shortCost) = spot(box, small);
      final shortBad = badness(short, shortCost, box);
      if (shortBad < wholeBad) {
        return (PlacedLabel(rect: inside(short), short: true), shortBad);
      }
    }
    return (PlacedLabel(rect: inside(whole), short: false), wholeBad);
  }

  final rightFirst = right();
  if (rightFirst != null) used.add(rightFirst.$1);
  final mySecond = my();
  used.clear();
  final myFirst = my();
  if (myFirst != null) used.add(myFirst.$1.rect);
  final rightSecond = right();
  used.clear();
  final swap =
      (myFirst?.$2 ?? 0) + (rightSecond?.$2 ?? 0) <
      (mySecond?.$2 ?? 0) + (rightFirst?.$2 ?? 0) - 0.5;
  correctAt = (swap ? rightSecond : rightFirst)?.$1;
  if (correctAt != null) used.add(correctAt);
  if ((swap ? myFirst : mySecond)?.$1 case final label?) {
    labels[mine!.seat] = label;
    used.add(label.rect);
  }

  for (final pin in ordered) {
    if (pin.isMe) continue;
    final box = heads[pin.seat]!.box;
    final (whole, cost) = spot(box, pin.label, strict: true);
    if (cost <= 0.5) {
      labels[pin.seat] = PlacedLabel(rect: whole, short: false);
      used.add(whole);
      continue;
    }
    if (pin.shortLabel case final small?) {
      final (short, shortCost) = spot(box, small, strict: true);
      if (shortCost > 0.5) continue;
      labels[pin.seat] = PlacedLabel(rect: short, short: true);
      used.add(short);
    }
  }
  return PlayerPinLayout(heads: heads, labels: labels, correctLabel: correctAt);
}
