import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/map/geo_point.dart';
import 'package:histoguessr/core/map/map_regions.dart';

bool _inside(MapBounds b, GeoPoint p) =>
    p.lat >= b.south && p.lat <= b.north && p.lng >= b.west && p.lng <= b.east;

void main() {
  const dbRegionIds = [
    'turkey',
    'europe',
    'middle_east',
    'asia',
    'africa',
    'americas',
    'oceania',
  ];

  test('every database region id has a bounds box', () {
    for (final id in dbRegionIds) {
      expect(regionBounds.containsKey(id), isTrue, reason: id);
    }
    expect(regionBounds.length, dbRegionIds.length);
  });

  test('boxes are valid', () {
    regionBounds.forEach((id, b) {
      expect(b.isValid, isTrue, reason: id);
    });
  });

  test('sample cities fall inside their region box', () {
    expect(
      _inside(regionBounds['turkey']!, const GeoPoint(41.0, 29.0)),
      isTrue,
    );
    expect(
      _inside(regionBounds['europe']!, const GeoPoint(48.85, 2.35)),
      isTrue,
    );
    expect(
      _inside(regionBounds['oceania']!, const GeoPoint(-33.9, 151.2)),
      isTrue,
    );
    expect(
      _inside(regionBounds['americas']!, const GeoPoint(-34.6, -58.4)),
      isTrue,
    );
    expect(
      _inside(regionBounds['africa']!, const GeoPoint(30.0, 31.2)),
      isTrue,
    );
  });

  test('null or unknown id means world view', () {
    expect(boundsForRegion(null), isNull);
    expect(boundsForRegion('atlantis'), isNull);
    expect(boundsForRegion('turkey'), regionBounds['turkey']);
  });
}
