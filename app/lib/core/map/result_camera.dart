import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'caption_layout.dart';
import 'geo_point.dart';
import 'map_fit.dart';

/// Lowest zoom of the result map (A12.3). MapLibre GL JS accepts down to −2;
/// two far apart points on a short map (Tokyo – Australia on a 145 px high
/// card) need less than zoom 0, or a pin's head is cut at the top edge.
const double resultMinZoom = -2;

/// Highest zoom the result fit goes to (points very close together).
const double resultMaxZoom = 16;

/// Width of a MapLibre tile at zoom 0: the world is 512 px wide there.
const double _tileSize = 512;

/// A camera: centre and zoom (MapLibre zoom, 512 px tiles).
class ResultCameraView {
  const ResultCameraView(this.center, this.zoom);

  final GeoPoint center;
  final double zoom;

  @override
  String toString() => 'ResultCameraView($center, z $zoom)';
}

/// Web Mercator x of [lng] in world units (0..1 for −180..180; unwrapped
/// longitudes past 180 go past 1).
double mercatorX(double lng) => (lng + 180) / 360;

/// Web Mercator y of [lat] in world units (0 = north edge, 1 = south edge).
double mercatorY(double lat) {
  final l = lat.clamp(-85.05112878, 85.05112878) * math.pi / 180;
  return (1 - math.log(math.tan(math.pi / 4 + l / 2)) / math.pi) / 2;
}

/// Latitude of the world unit [y] ([mercatorY] the other way round).
double latitudeOf(double y) {
  final n = math.pi * (1 - 2 * y);
  return math.atan((math.exp(n) - math.exp(-n)) / 2) * 180 / math.pi;
}

/// The camera that shows [bounds] (all result points, pins drawn above
/// their points) on a [map] of logical size, the way `fitBounds` does with
/// [padding] (caption room), but never cutting a pin (A12.3):
///
/// * the zoom may go below 0 (down to [minZoom]) when the points are far
///   apart north–south on a short map;
/// * when even that leaves too little room for the wanted padding, the top
///   wins: the head of the highest pin ([pinHeight] + [edge]) stays inside,
///   the bottom padding (attribution room) shrinks first, down to [edge];
/// * sideways the points keep at least half a pin + [edge] from the edges.
///
/// A degenerate box (one point) is shown at [singlePointZoom], the pin
/// fully inside.
///
/// One world at most (A12.3): the zoom stays at or above the one where the
/// world is as wide as the map, so no pin or caption shows twice and the map
/// never spans more than 360°. Only when the points do not fit north–south
/// at that zoom (both pins whole comes first) the camera goes further out;
/// it then keeps the content centred so the world copies of the pins stay
/// off the map ([worldCopiesClear]).
///
/// [reserved]: the map's own buttons in the top corners (enlarge on the
/// left, the +/− column on the right). A pin standing at [pins] must not end
/// up under them: when one would, the camera moves it out, sideways or
/// down, whichever keeps the larger zoom (A12.3: far apart points east–west
/// on a short map put the guess pin under the enlarge button). A pin's tip
/// behind the attribution label is moved clear too ([_clearOfAttribution]).
ResultCameraView fitResultCamera({
  required Size map,
  required MapBounds bounds,
  required EdgeInsets padding,
  List<GeoPoint> pins = const [],
  MapReservedAreas? reserved,
  double pinHeight = resultPinHeight,
  double pinWidth = 32,
  double edge = 4,
  double minZoom = resultMinZoom,
  double maxZoom = resultMaxZoom,
  double singlePointZoom = 6,
  double maxPaddingShare = 0.4,
}) {
  final camera = _fitOnMap(
    map: map,
    bounds: bounds,
    padding: padding,
    pins: pins,
    reserved: reserved,
    pinHeight: pinHeight,
    pinWidth: pinWidth,
    edge: edge,
    minZoom: minZoom,
    maxZoom: maxZoom,
    singlePointZoom: singlePointZoom,
    maxPaddingShare: maxPaddingShare,
  );
  return _clearOfAttribution(
    camera: camera,
    map: map,
    pins: pins,
    reserved: reserved,
    pinHeight: pinHeight,
    pinWidth: pinWidth,
    edge: edge,
    minZoom: minZoom,
  );
}

/// Moves [camera] so that no pin tip stands behind the attribution label
/// (A12.4b: Buenos Aires on a short map). Tried in this order: up as far as
/// the highest pin head allows, sideways past the label's end, further out.
/// Every pin stays whole and off the buttons; when nothing works the camera
/// stays as it was (a whole pin comes first).
ResultCameraView _clearOfAttribution({
  required ResultCameraView camera,
  required Size map,
  required List<GeoPoint> pins,
  required MapReservedAreas? reserved,
  required double pinHeight,
  required double pinWidth,
  required double edge,
  required double minZoom,
}) {
  final label = reserved?.attributionIn(map);
  if (label == null || pins.isEmpty) return camera;
  final half = pinWidth / 2;
  final corners = [
    if (!reserved!.topLeft.isEmpty) Offset.zero & reserved.topLeft,
    if (!reserved.topRight.isEmpty)
      Rect.fromLTWH(
        map.width - reserved.topRight.width,
        0,
        reserved.topRight.width,
        reserved.topRight.height,
      ),
  ];
  List<Offset> tips(ResultCameraView c) => [
    for (final p in pins) projectOnResultCamera(p, c, map),
  ];
  Rect box(Offset t) =>
      Rect.fromLTRB(t.dx - half, t.dy - pinHeight, t.dx + half, t.dy);
  bool hidden(Offset t) => box(t).overlaps(label);
  bool good(ResultCameraView c) =>
      tips(c).every((t) {
        final b = box(t);
        return !hidden(t) &&
            b.top >= edge - 0.5 &&
            b.bottom <= map.height + 0.5 &&
            b.left >= -0.5 &&
            b.right <= map.width + 0.5 &&
            corners.every((k) => !b.overlaps(k));
      }) &&
      worldCopiesClear(pins: pins, camera: c, map: map, pinWidth: pinWidth);

  /// The camera at [zoom] with the content moved by ([dx], [dy]) px.
  ResultCameraView moved(ResultCameraView c, double dx, double dy) {
    final world = _tileSize * math.pow(2, c.zoom).toDouble();
    var lng = c.center.lng - dx / world * 360;
    lng = ((lng + 180) % 360 + 360) % 360 - 180;
    final y = (mercatorY(c.center.lat) - dy / world).clamp(0.0, 1.0);
    return ResultCameraView(GeoPoint(latitudeOf(y), lng), c.zoom);
  }

  final now = tips(camera);
  if (!now.any(hidden)) return camera;
  final low = now.where(hidden);
  final up = low.map((t) => t.dy).reduce(math.max) - (label.top - 1);
  final lifted = moved(camera, 0, -up);
  if (good(lifted)) return lifted;
  final right = label.right + 1 - low.map((t) => t.dx - half).reduce(math.min);
  final aside = moved(camera, right, 0);
  if (good(aside)) return aside;
  for (var z = camera.zoom - 0.1; z >= minZoom; z -= 0.1) {
    // The highest pin at the top edge, the rest follows.
    final out = ResultCameraView(camera.center, z);
    final top = tips(out).map((t) => t.dy).reduce(math.min);
    final c = moved(out, 0, pinHeight + edge - top);
    if (good(c)) return c;
  }
  return camera;
}

ResultCameraView _fitOnMap({
  required Size map,
  required MapBounds bounds,
  required EdgeInsets padding,
  required List<GeoPoint> pins,
  required MapReservedAreas? reserved,
  required double pinHeight,
  required double pinWidth,
  required double edge,
  required double minZoom,
  required double maxZoom,
  required double singlePointZoom,
  required double maxPaddingShare,
}) {
  ResultCameraView fitWith(double floor, {EdgeInsets? pad}) =>
      _fitClearOfCorners(
        map: map,
        bounds: bounds,
        padding: pad ?? padding,
        pins: pins,
        reserved: reserved,
        pinHeight: pinHeight,
        pinWidth: pinWidth,
        edge: edge,
        minZoom: floor,
        maxZoom: maxZoom,
        singlePointZoom: singlePointZoom,
        maxPaddingShare: maxPaddingShare,
      );

  final floor = oneWorldZoom(map.width);
  final oneWorld = fitWith(math.max(minZoom, floor));
  if (floor <= minZoom) return oneWorld;
  // Without pin points the box corners stand for them.
  final points = pins.isNotEmpty
      ? pins
      : [
          GeoPoint(bounds.north, bounds.west),
          GeoPoint(bounds.south, bounds.east),
        ];
  bool whole(ResultCameraView c) => points.every((p) {
    final s = projectOnResultCamera(p, c, map);
    return s.dy - pinHeight >= -0.5 && s.dy <= map.height + 0.5;
  });
  if (whole(oneWorld)) return oneWorld;
  // Out past one world: as little as the pins need (the caption room would
  // push the zoom far lower, the world much narrower than the map).
  final out = fitWith(minZoom, pad: EdgeInsets.zero);
  if (worldCopiesClear(
    pins: points,
    camera: out,
    map: map,
    pinWidth: pinWidth,
  )) {
    return out;
  }
  // The world is narrower than the map now: centre the points so their
  // copies on both sides stay off the map.
  final xs = points.map((p) => projectOnResultCamera(p, out, map).dx);
  final mid = (xs.reduce(math.min) + xs.reduce(math.max)) / 2;
  final world = _tileSize * math.pow(2, out.zoom).toDouble();
  var lng = out.center.lng + (mid - map.width / 2) / world * 360;
  lng = ((lng + 180) % 360 + 360) % 360 - 180;
  return ResultCameraView(GeoPoint(out.center.lat, lng), out.zoom);
}

/// The zoom at which the world (512 px tiles) is exactly [mapWidth] wide.
double oneWorldZoom(double mapWidth) =>
    math.log(math.max(1.0, mapWidth) / _tileSize) / math.ln2;

/// Whether no world copy of a pin at [pins] (pin [pinWidth] wide) reaches
/// into a [map] seen through [camera] (A12.3, for checks and tests).
bool worldCopiesClear({
  required List<GeoPoint> pins,
  required ResultCameraView camera,
  required Size map,
  double pinWidth = 32,
}) {
  final world = _tileSize * math.pow(2, camera.zoom).toDouble();
  for (final p in pins) {
    final x = projectOnResultCamera(p, camera, map).dx;
    for (final copy in [x - world, x + world]) {
      if (copy + pinWidth / 2 > 0 && copy - pinWidth / 2 < map.width) {
        return false;
      }
    }
  }
  return true;
}

ResultCameraView _fitClearOfCorners({
  required Size map,
  required MapBounds bounds,
  required EdgeInsets padding,
  required List<GeoPoint> pins,
  required MapReservedAreas? reserved,
  required double pinHeight,
  required double pinWidth,
  required double edge,
  required double minZoom,
  required double maxZoom,
  required double singlePointZoom,
  required double maxPaddingShare,
}) {
  ResultCameraView fit(EdgeInsets p, {double share = 0}) => _fitCamera(
    map: map,
    bounds: bounds,
    padding: p,
    pinHeight: pinHeight,
    pinWidth: pinWidth,
    edge: edge,
    minZoom: minZoom,
    maxZoom: maxZoom,
    singlePointZoom: singlePointZoom,
    maxPaddingShare: share == 0 ? maxPaddingShare : share,
  );

  var pad = padding;
  var camera = fit(pad);
  final corners = reserved == null
      ? const <(Rect, bool, bool)>[]
      : <(Rect, bool, bool)>[
          if (!reserved.topLeft.isEmpty)
            (Offset.zero & reserved.topLeft, true, false),
          if (!reserved.topRight.isEmpty)
            (
              Rect.fromLTWH(
                map.width - reserved.topRight.width,
                0,
                reserved.topRight.width,
                reserved.topRight.height,
              ),
              false,
              false,
            ),
          if (!reserved.bottomLeft.isEmpty)
            (
              Rect.fromLTWH(
                0,
                map.height - reserved.bottomLeft.height,
                reserved.bottomLeft.width,
                reserved.bottomLeft.height,
              ),
              true,
              true,
            ),
          if (!reserved.bottomRight.isEmpty)
            (
              Rect.fromLTWH(
                map.width - reserved.bottomRight.width,
                map.height - reserved.bottomRight.height,
                reserved.bottomRight.width,
                reserved.bottomRight.height,
              ),
              false,
              true,
            ),
        ];
  if (corners.isEmpty || pins.isEmpty) return camera;

  // A pin is drawn above its point: [pinWidth] wide, [pinHeight] high.
  Rect pinBox(GeoPoint p, ResultCameraView c) {
    final s = projectOnResultCamera(p, c, map);
    return Rect.fromLTRB(
      s.dx - pinWidth / 2,
      s.dy - pinHeight,
      s.dx + pinWidth / 2,
      s.dy,
    );
  }

  bool clear(ResultCameraView c) => pins.every((p) {
    final box = pinBox(p, c);
    return corners.every((k) => !box.overlaps(k.$1.inflate(edge - 0.5)));
  });

  // A few rounds: each one moves the pins out of one corner more.
  for (var round = 0; round < 4 && !clear(camera); round++) {
    var changed = false;
    for (final (rect, left, low) in corners) {
      if (pins.every((p) => !pinBox(p, camera).overlaps(rect.inflate(edge)))) {
        continue;
      }
      final aside = left
          ? pad.copyWith(
              left: math.max(pad.left, rect.right + edge + pinWidth / 2),
            )
          : pad.copyWith(
              right: math.max(
                pad.right,
                map.width - rect.left + edge + pinWidth / 2,
              ),
            );
      // Past the corner up or down: under a top one, over a bottom one.
      final down = low
          ? pad.copyWith(
              bottom: math.max(pad.bottom, map.height - rect.top + edge),
            )
          : pad.copyWith(
              top: math.max(pad.top, rect.bottom + edge + pinHeight),
            );
      // The corner padding may exceed the usual share of the map.
      final a = fit(aside, share: 0.5);
      final d = fit(down, share: 0.75);
      final aClear = clear(a);
      final dClear = clear(d);
      final pickDown = dClear && (!aClear || d.zoom > a.zoom);
      pad = pickDown ? down : aside;
      camera = pickDown ? d : a;
      changed = true;
    }
    if (!changed) break;
  }
  return camera;
}

ResultCameraView _fitCamera({
  required Size map,
  required MapBounds bounds,
  required EdgeInsets padding,
  required double pinHeight,
  required double pinWidth,
  required double edge,
  required double minZoom,
  required double maxZoom,
  required double singlePointZoom,
  required double maxPaddingShare,
}) {
  final x0 = mercatorX(bounds.west);
  final x1 = mercatorX(bounds.east);
  final y0 = mercatorY(bounds.north);
  final y1 = mercatorY(bounds.south);
  final dx = math.max(0.0, x1 - x0);
  final dy = math.max(0.0, y1 - y0);
  final w = math.max(1.0, map.width);
  final h = math.max(1.0, map.height);

  // The least room a pin needs around the points.
  final minTop = pinHeight + edge;
  final minBottom = edge;
  final minSide = pinWidth / 2 + edge;

  // Wanted padding, each side at most [maxPaddingShare] of the map (the
  // points keep room) but never less than the pins need.
  double side(double v, double least, double extent) =>
      v.clamp(least, math.max(least, extent * maxPaddingShare)).toDouble();
  final top = side(padding.top, minTop, h);
  final bottom = side(padding.bottom, minBottom, h);
  final left = side(padding.left, minSide, w);
  final right = side(padding.right, minSide, w);

  double zoomFor(double room, double extent) => extent <= 0
      ? double.infinity
      : (room <= 0
            ? double.negativeInfinity
            : math.log(room / (extent * _tileSize)) / math.ln2);

  double zoom;
  if (dx <= 0 && dy <= 0) {
    zoom = singlePointZoom;
  } else {
    // With the wanted padding; when the padding alone fills the map, a bit
    // further out than the room the pins need (the gaps below then share
    // what is left, the top first).
    final full = math.min(
      zoomFor(w - left - right, dx),
      zoomFor(h - top - bottom, dy),
    );
    final least = math.min(
      zoomFor(w - 2 * minSide, dx),
      zoomFor(h - minTop - minBottom, dy),
    );
    zoom = full.isFinite ? full : least - 0.5;
    if (!zoom.isFinite) zoom = minZoom;
  }
  zoom = zoom.clamp(minZoom, maxZoom).toDouble();

  final world = _tileSize * math.pow(2, zoom).toDouble();
  final contentW = dx * world;
  final contentH = dy * world;

  // Vertical place: centred inside the wanted padding when it fits; else
  // the top keeps its room first (the pin head), the bottom gives way.
  final freeV = h - contentH;
  double topGap;
  if (freeV >= top + bottom) {
    topGap = top + (freeV - top - bottom) / 2;
  } else {
    topGap = math.min(top, math.max(minTop, freeV - minBottom));
  }
  final freeH = w - contentW;
  double leftGap;
  if (freeH >= left + right) {
    leftGap = left + (freeH - left - right) / 2;
  } else {
    leftGap = math.max(minSide, freeH / 2);
  }

  final cx = x0 * world - leftGap + w / 2;
  final cy = y0 * world - topGap + h / 2;
  var lng = cx / world * 360 - 180;
  lng = ((lng + 180) % 360 + 360) % 360 - 180;
  final lat = latitudeOf((cy / world).clamp(0.0, 1.0));
  return ResultCameraView(GeoPoint(lat, lng), zoom);
}

/// Where [point] lands on a [map] seen through [camera] (logical px; the
/// point's longitude may be unwrapped past 180). For tests and checks.
Offset projectOnResultCamera(
  GeoPoint point,
  ResultCameraView camera,
  Size map,
) {
  final world = _tileSize * math.pow(2, camera.zoom).toDouble();
  var dx = (mercatorX(point.lng) - mercatorX(camera.center.lng)) * world;
  // Nearest world copy.
  while (dx > world / 2) {
    dx -= world;
  }
  while (dx < -world / 2) {
    dx += world;
  }
  final dy = (mercatorY(point.lat) - mercatorY(camera.center.lat)) * world;
  return Offset(map.width / 2 + dx, map.height / 2 + dy);
}
