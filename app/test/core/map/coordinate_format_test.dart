import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/map/coordinate_format.dart';
import 'package:histoguessr/core/map/geo_point.dart';

const tr = CoordinateLabels(north: 'K', south: 'G', east: 'D', west: 'B');
const en = CoordinateLabels(north: 'N', south: 'S', east: 'E', west: 'W');

void main() {
  test('north-east, tr and en', () {
    expect(
      formatCoordinate(const GeoPoint(41.0451, 29.0149), tr),
      '41.05° K, 29.01° D',
    );
    expect(
      formatCoordinate(const GeoPoint(41.0451, 29.0149), en),
      '41.05° N, 29.01° E',
    );
  });

  test('south and west use the opposite letters and no minus sign', () {
    expect(
      formatCoordinate(const GeoPoint(-33.8688, -151.2093), tr),
      '33.87° G, 151.21° B',
    );
    expect(
      formatCoordinate(const GeoPoint(-33.8688, -151.2093), en),
      '33.87° S, 151.21° W',
    );
  });

  test('zero and the extremes', () {
    expect(formatCoordinate(const GeoPoint(0, 0), tr), '0.00° K, 0.00° D');
    expect(
      formatCoordinate(const GeoPoint(90, 180), en),
      '90.00° N, 180.00° E',
    );
    expect(
      formatCoordinate(const GeoPoint(-90, -180), en),
      '90.00° S, 180.00° W',
    );
  });

  test('two decimals, padded', () {
    expect(formatCoordinate(const GeoPoint(5.5, 7), en), '5.50° N, 7.00° E');
  });
}
