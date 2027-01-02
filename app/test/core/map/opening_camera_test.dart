import 'dart:math' as math;

import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/map/geo_point.dart';
import 'package:histoguessr/core/map/guess_map.dart';
import 'package:histoguessr/core/map/opening_camera.dart';
import 'package:histoguessr/core/map/result_camera.dart';

/// R1: what the guess map shows first when a game has no region.
void main() {
  const cities = <String, GeoPoint>{
    'Reykjavik': GeoPoint(64.1, -21.9),
    'London': GeoPoint(51.5, -0.1),
    'Ankara': GeoPoint(39.9, 32.9),
    'Cairo': GeoPoint(30, 31.2),
    'Lagos': GeoPoint(6.5, 3.4),
    'Cape Town': GeoPoint(-33.9, 18.4),
    'Mumbai': GeoPoint(19.1, 72.9),
    'Beijing': GeoPoint(39.9, 116.4),
    'Tokyo': GeoPoint(35.7, 139.7),
    'Sydney': GeoPoint(-33.9, 151.2),
    'Auckland': GeoPoint(-36.8, 174.8),
    'Anchorage': GeoPoint(61.2, -149.9),
    'Los Angeles': GeoPoint(34.1, -118.2),
    'New York': GeoPoint(40.7, -74),
    'Mexico City': GeoPoint(19.4, -99.1),
    'Lima': GeoPoint(-12, -77),
    'Santiago': GeoPoint(-33.4, -70.7),
    'Buenos Aires': GeoPoint(-34.6, -58.4),
  };

  double world(GuessCameraSnapshot c) => 512 * math.pow(2, c.zoom).toDouble();

  // Small maps of phones and tablets, desktop cards (also the lowest), the
  // enlarged desktop panel, full screens that are wider than high.
  for (final map in const [
    Size(300, 180),
    Size(318, 216),
    Size(348, 174),
    Size(348, 216),
    Size(700, 216),
    Size(290, 120),
    Size(383, 120),
    Size(383, 145),
    Size(470, 190),
    Size(396, 260),
    Size(780, 420),
    Size(900, 420),
    Size(1180, 560),
    Size(844, 300),
  ]) {
    test('$map: every inhabited continent', () {
      final c = worldOpeningCamera(map);
      final view = ResultCameraView(c.center, c.zoom);
      for (final MapEntry(key: name, value: at) in cities.entries) {
        final p = projectOnResultCamera(at, view, map);
        expect(p.dx, inInclusiveRange(0, map.width), reason: name);
        expect(p.dy, inInclusiveRange(0, map.height), reason: name);
      }
      // MapLibre takes this camera as it is: never higher than the world.
      expect(world(c), greaterThanOrEqualTo(map.height - 0.01));
      // As large as possible: one side is used up.
      final high = world(c) * (mercatorY(-47) - mercatorY(68));
      expect(
        (world(c) - map.width).abs() < 0.5 || (high - map.height).abs() < 0.5,
        isTrue,
      );
    });
  }

  // The full-screen map of a phone held upright.
  for (final map in const [Size(360, 560), Size(390, 700), Size(768, 900)]) {
    test('$map: higher than wide, filled from top to bottom', () {
      final c = worldOpeningCamera(map);
      expect(world(c), closeTo(map.height, 0.01));
      expect(c.center.lng, 10);
      expect(c.center.lat, closeTo(0, 0.01));
      final view = ResultCameraView(c.center, c.zoom);
      for (final name in ['London', 'Ankara', 'Cairo', 'Lagos', 'Cape Town']) {
        final p = projectOnResultCamera(cities[name]!, view, map);
        expect(p.dx, inInclusiveRange(0, map.width), reason: name);
        expect(p.dy, inInclusiveRange(0, map.height), reason: name);
      }
    });
  }

  test('a map without a size yet still gets a camera', () {
    final c = worldOpeningCamera(Size.zero);
    expect(c.zoom, 0);
    expect(c.center.lng, 10);
  });

  group('the opening follows the size only until the player moves the map', () {
    const a = GuessCameraSnapshot(GeoPoint(19, 10), -0.5);
    const moved = GuessCameraSnapshot(GeoPoint(19, 14), -0.5);
    const zoomed = GuessCameraSnapshot(GeoPoint(19, 10), 0.5);

    test('untouched, moved, zoomed', () {
      final w = OpeningWatch();
      expect(w.untouched(a), isFalse, reason: 'not opened yet');
      w.opened(a);
      expect(w.untouched(a), isTrue);
      expect(w.untouched(moved), isFalse);
      expect(w.untouched(zoomed), isFalse);
      expect(w.untouched(null), isFalse);
    });

    test('on the way to the new opening nothing counts as a touch', () {
      final w = OpeningWatch()
        ..opened(a)
        ..expect();
      expect(w.untouched(moved), isTrue);
      w.opened(zoomed);
      expect(w.untouched(a), isFalse);
      expect(w.untouched(zoomed), isTrue);
    });

    test('somewhere else on purpose', () {
      final w = OpeningWatch()
        ..opened(a)
        ..left();
      expect(w.untouched(a), isFalse);
    });
  });
}
