import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/map/geo_circle.dart';
import 'package:histoguessr/core/map/geo_point.dart';

void main() {
  test('closed ring with steps+1 points at the radius', () {
    const center = GeoPoint(41.0, 29.0);
    final ring = geoCirclePolygon(center, 100, steps: 32);
    expect(ring.length, 33);
    expect(ring.first, ring.last);
    for (final p in ring) {
      expect(haversineKm(center, p), closeTo(100, 0.01));
    }
  });

  test('works near the antimeridian and the equator', () {
    const center = GeoPoint(0, 179.9);
    final ring = geoCirclePolygon(center, 50);
    for (final p in ring) {
      expect(p.lng, inInclusiveRange(-180, 180));
      expect(haversineKm(center, p), closeTo(50, 0.01));
    }
  });

  test('haversine: Istanbul to Ankara is about 350 km', () {
    expect(
      haversineKm(
        const GeoPoint(41.0082, 28.9784),
        const GeoPoint(39.9334, 32.8597),
      ),
      closeTo(350, 10),
    );
  });
}
