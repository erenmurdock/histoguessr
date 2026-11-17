import 'dart:math' as math;

import 'geo_point.dart';

/// Closed ring (first point repeated at the end) of [steps] points at
/// [radiusKm] from [center], as great-circle destination points. Used for the
/// acceptance-radius ring in the result view.
List<GeoPoint> geoCirclePolygon(
  GeoPoint center,
  double radiusKm, {
  int steps = 64,
}) {
  double rad(double d) => d * math.pi / 180;
  double deg(double r) => r * 180 / math.pi;
  final lat1 = rad(center.lat);
  final lng1 = rad(center.lng);
  final d = radiusKm / earthRadiusKm;
  final ring = <GeoPoint>[];
  for (var i = 0; i < steps; i++) {
    final bearing = 2 * math.pi * i / steps;
    final lat2 = math.asin(
      math.sin(lat1) * math.cos(d) +
          math.cos(lat1) * math.sin(d) * math.cos(bearing),
    );
    final lng2 =
        lng1 +
        math.atan2(
          math.sin(bearing) * math.sin(d) * math.cos(lat1),
          math.cos(d) - math.sin(lat1) * math.sin(lat2),
        );
    var lngDeg = deg(lng2);
    lngDeg = ((lngDeg + 540) % 360) - 180;
    ring.add(GeoPoint(deg(lat2), lngDeg));
  }
  ring.add(ring.first);
  return ring;
}
