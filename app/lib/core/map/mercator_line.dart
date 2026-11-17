import 'dart:math' as math;

import 'geo_point.dart';

/// Straight line on the screen (Web Mercator) between the guess and the
/// answer (A5.4 browser fix). The map draws a GeoJSON segment straight in its
/// projection, so a two-point line is already straight; this file only
/// provides the pieces around it: the short way across the antimeridian and
/// the point at a fraction of the line (for the grow animation and the
/// distance label), linear in Mercator x and y.

/// Mercator y of [lat] in "world units" where the full circle is 2π
/// (lat ±85.0511° → ±π). Latitudes are clamped to the Mercator range.
double mercatorY(double lat) {
  final clamped = lat.clamp(-85.05112878, 85.05112878).toDouble();
  final phi = clamped * math.pi / 180;
  return math.log(math.tan(math.pi / 4 + phi / 2));
}

/// Inverse of [mercatorY].
double latFromMercatorY(double y) =>
    (2 * math.atan(math.exp(y)) - math.pi / 2) * 180 / math.pi;

/// [lng] shifted by multiples of 360 so it is within 180° of [reference]: the
/// short way round. A line from 179° to −179° ends at 181°.
double unwrapLongitude(double lng, double reference) {
  var value = lng;
  while (value - reference > 180) {
    value -= 360;
  }
  while (value - reference < -180) {
    value += 360;
  }
  return value;
}

/// The two end points of the straight line from [from] to [to], the second
/// one unwrapped (see [unwrapLongitude]); never crosses the map edge.
List<GeoPoint> straightLine(GeoPoint from, GeoPoint to) => [
  from,
  GeoPoint(to.lat, unwrapLongitude(to.lng, from.lng)),
];

/// The point at fraction [t] (0..1) of the straight screen line [line]
/// (two points from [straightLine]): linear in longitude and Mercator y.
GeoPoint pointOnLine(List<GeoPoint> line, double t) {
  final a = line.first;
  final b = line.last;
  final f = t.clamp(0.0, 1.0).toDouble();
  if (f <= 0) return a;
  if (f >= 1) return b;
  final ya = mercatorY(a.lat);
  final yb = mercatorY(b.lat);
  return GeoPoint(
    latFromMercatorY(ya + (yb - ya) * f),
    a.lng + (b.lng - a.lng) * f,
  );
}

/// The part of [line] from its start up to the fraction [t] (always two
/// points; at t = 0 both are the start).
List<GeoPoint> partialLine(List<GeoPoint> line, double t) => [
  line.first,
  pointOnLine(line, t),
];

/// Middle of the line on the screen.
GeoPoint lineMidpoint(List<GeoPoint> line) => pointOnLine(line, 0.5);
