import 'package:flutter/widgets.dart' show Offset, Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/map/geo_point.dart';
import 'package:histoguessr/core/map/opening_camera.dart';
import 'package:histoguessr/core/map/result_camera.dart';

/// A12.4d: what the phone's small map shows when a game has no region.
void main() {
  const visible = <String, GeoPoint>{
    'Ankara': GeoPoint(39.9, 32.9),
    'Van': GeoPoint(38.5, 43.4),
    'London': GeoPoint(51.5, -0.1),
    'Berlin': GeoPoint(52.5, 13.4),
    'Lisbon': GeoPoint(38.7, -9.1),
    'Algiers': GeoPoint(36.8, 3.1),
    'Cairo': GeoPoint(30, 31.2),
    'Crete': GeoPoint(35.3, 24.9),
  };
  // Inner size of the small map: 360x740, 390x664, 390x844, a phone held
  // sideways, a tablet.
  for (final map in const [
    Size(318, 216),
    Size(348, 174),
    Size(348, 216),
    Size(300, 180),
    Size(700, 216),
  ]) {
    test('$map: Europe, Turkey, the Mediterranean, North Africa', () {
      final c = phoneOpeningCamera(map);
      expect(c.center.lat, 42);
      expect(c.center.lng, 22);
      final view = ResultCameraView(c.center, c.zoom);
      for (final MapEntry(key: name, value: at) in visible.entries) {
        final Offset p = projectOnResultCamera(at, view, map);
        expect(p.dx, inInclusiveRange(4, map.width - 4), reason: name);
        expect(p.dy, inInclusiveRange(4, map.height - 4), reason: name);
      }
      // Not the old view (West Africa and the Atlantic in the middle).
      final lagos = projectOnResultCamera(const GeoPoint(6.5, 3.4), view, map);
      expect(lagos.dy, greaterThan(map.height));
    });
  }

  test('a map without a size yet still opens on the centre', () {
    final c = phoneOpeningCamera(Size.zero);
    expect(c.center.lat, 42);
    expect(c.zoom, inInclusiveRange(1, 2));
  });
}
