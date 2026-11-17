import 'geo_point.dart';

/// Direction letters, already localized (tr: K G D B, en: N S E W).
class CoordinateLabels {
  const CoordinateLabels({
    required this.north,
    required this.south,
    required this.east,
    required this.west,
  });

  final String north;
  final String south;
  final String east;
  final String west;
}

String _two(double v) {
  // Round half away from zero on the magnitude, then avoid "-0.00".
  final s = v.abs().toStringAsFixed(2);
  return s;
}

/// "41.05° K, 29.01° D": magnitude with 2 decimals (about 1 km) and a
/// direction letter; negative latitude is south, negative longitude west.
String formatCoordinate(GeoPoint p, CoordinateLabels labels) {
  final lat = '${_two(p.lat)}° ${p.lat < 0 ? labels.south : labels.north}';
  final lng = '${_two(p.lng)}° ${p.lng < 0 ? labels.west : labels.east}';
  return '$lat, $lng';
}
