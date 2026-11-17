import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/map/geo_point.dart';
import 'package:histoguessr/core/map/mercator_line.dart';

void main() {
  group('mercator helpers', () {
    test('mercatorY round trip', () {
      for (final lat in [-80.0, -45.0, 0.0, 12.5, 41.0, 70.0]) {
        expect(latFromMercatorY(mercatorY(lat)), closeTo(lat, 1e-9));
      }
    });

    test('equator is 0, the poles are clamped', () {
      expect(mercatorY(0), closeTo(0, 1e-12));
      expect(mercatorY(90).isFinite, isTrue);
      expect(mercatorY(-90), closeTo(-mercatorY(90), 1e-9));
    });
  });

  group('straightLine', () {
    test('two points, first unchanged', () {
      const a = GeoPoint(41, 29);
      const b = GeoPoint(39.9, 32.8);
      final line = straightLine(a, b);
      expect(line, [a, b]);
    });

    test('antimeridian: east across 180 continues past it (179 -> 181)', () {
      final line = straightLine(
        const GeoPoint(0, 179),
        const GeoPoint(0, -179),
      );
      expect(line.last.lng, closeTo(181, 1e-9));
    });

    test('antimeridian: west across -180 (-178 -> -183)', () {
      final line = straightLine(
        const GeoPoint(10, -178),
        const GeoPoint(-10, 177),
      );
      expect(line.last.lng, closeTo(-183, 1e-9));
    });

    test('the long way is never taken: |dLng| <= 180', () {
      for (final (a, b) in [
        (const GeoPoint(0, 170), const GeoPoint(0, -170)),
        (const GeoPoint(0, -170), const GeoPoint(0, 170)),
        (const GeoPoint(30, 10), const GeoPoint(-30, -150)),
        (const GeoPoint(30, 10), const GeoPoint(-30, 100)),
      ]) {
        final line = straightLine(a, b);
        expect((line.last.lng - line.first.lng).abs(), lessThanOrEqualTo(180));
      }
    });
  });

  group('pointOnLine', () {
    final line = straightLine(const GeoPoint(10, 20), const GeoPoint(50, 60));

    test('ends', () {
      expect(pointOnLine(line, 0), line.first);
      expect(pointOnLine(line, 1), line.last);
      expect(pointOnLine(line, -1), line.first);
      expect(pointOnLine(line, 2), line.last);
    });

    test('longitude is linear, Mercator y is linear (not latitude)', () {
      final p = pointOnLine(line, 0.25);
      expect(p.lng, closeTo(30, 1e-9));
      final ya = mercatorY(10), yb = mercatorY(50);
      expect(mercatorY(p.lat), closeTo(ya + (yb - ya) * 0.25, 1e-9));
      // plain latitude interpolation would give 20
      expect(p.lat, isNot(closeTo(20, 0.05)));
    });

    test('midpoint is the screen middle', () {
      final m = lineMidpoint(line);
      expect(m.lng, closeTo(40, 1e-9));
      expect(
        mercatorY(m.lat),
        closeTo((mercatorY(10) + mercatorY(50)) / 2, 1e-9),
      );
    });

    test('crossing the antimeridian: the middle is past 180', () {
      final l = straightLine(const GeoPoint(0, 170), const GeoPoint(0, -170));
      expect(lineMidpoint(l).lng, closeTo(180, 1e-9));
    });

    test('same latitude stays on that latitude', () {
      final l = straightLine(const GeoPoint(35, 0), const GeoPoint(35, 40));
      expect(pointOnLine(l, 0.5).lat, closeTo(35, 1e-9));
    });
  });

  group('partialLine', () {
    final line = straightLine(const GeoPoint(0, 0), const GeoPoint(20, 40));

    test('always two points', () {
      expect(partialLine(line, 0), [line.first, line.first]);
      expect(partialLine(line, 0.5).length, 2);
      expect(partialLine(line, 1), line);
    });

    test('grows monotonically in longitude', () {
      var last = -1.0;
      for (var i = 0; i <= 10; i++) {
        final p = partialLine(line, i / 10).last;
        expect(p.lng, greaterThanOrEqualTo(last));
        last = p.lng;
      }
    });
  });
}
