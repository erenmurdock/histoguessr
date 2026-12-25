import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/map/caption_layout.dart';
import 'package:histoguessr/core/map/geo_point.dart';
import 'package:histoguessr/core/map/map_fit.dart';
import 'package:histoguessr/core/map/map_overlay.dart';
import 'package:histoguessr/core/map/result_camera.dart';

/// The fit box and pin points of a result, as the screen builds them.
({MapBounds? box, List<GeoPoint> pins}) _result(GeoPoint guess, GeoPoint at) {
  final o = buildMapOverlay(
    selected: guess,
    result: WhereResult(correct: at, acceptanceRadiusKm: 0),
  );
  final path = o.linePath!;
  return (box: o.fitBounds, pins: [path.first, path.last]);
}

const _small = Size(383, 145); // desktop "Konum" card, 1536x730 at 125 %
const _phone = Size(334, 170);
const _large = Size(900, 520);

// The real caption padding of the small map ("Tahminin" / "Gerçek").
final EdgeInsets _padding = resultFitPadding(
  captions: const ['Tahminin', 'Gerçek'],
  controlsWidth: 52,
  attributionHeight: 18,
);

void _expectPinsInside(
  ResultCameraView camera,
  List<GeoPoint> pins,
  Size map,
  String what,
) {
  for (final p in pins) {
    final s = projectOnResultCamera(p, camera, map);
    // The pin is drawn above its point: its head must be inside too.
    expect(
      s.dy - resultPinHeight,
      greaterThanOrEqualTo(0),
      reason: '$what: head of $p cut at the top ($s, $camera)',
    );
    expect(s.dy, lessThanOrEqualTo(map.height), reason: '$what: $p below');
    expect(s.dx, greaterThanOrEqualTo(16), reason: '$what: $p left ($s)');
    expect(
      s.dx,
      lessThanOrEqualTo(map.width - 16),
      reason: '$what: $p right ($s)',
    );
  }
}

void main() {
  final cases = <String, (GeoPoint, GeoPoint)>{
    'Tokyo – Australia': (
      const GeoPoint(-33.87, 151.21), // guess: Sydney
      const GeoPoint(35.68, 139.69), // answer: Tokyo
    ),
    'Norway – South Africa': (
      const GeoPoint(69.65, 18.96), // Tromsø
      const GeoPoint(-33.92, 18.42), // Cape Town
    ),
    'Chile – Canada': (
      const GeoPoint(-53.16, -70.91), // Punta Arenas
      const GeoPoint(62.45, -114.37), // Yellowknife
    ),
    'across the antimeridian': (
      const GeoPoint(-17.7, 178.0), // Fiji
      const GeoPoint(64.8, -147.7), // Fairbanks
    ),
    'Istanbul – Ankara': (
      const GeoPoint(41.01, 28.98),
      const GeoPoint(39.93, 32.86),
    ),
  };

  for (final entry in cases.entries) {
    for (final map in [_small, _phone, _large]) {
      test('${entry.key}: both pins whole on ${map.width}x${map.height}', () {
        final (guess, at) = entry.value;
        final r = _result(guess, at);
        final camera = fitResultCamera(
          map: map,
          bounds: r.box!,
          padding: _padding,
        );
        expect(camera.zoom, greaterThanOrEqualTo(resultMinZoom));
        _expectPinsInside(camera, r.pins, map, entry.key);
      });
    }
  }

  test('far north-south points on a short map zoom out below 0', () {
    final r = _result(
      const GeoPoint(-33.87, 151.21),
      const GeoPoint(35.68, 139.69),
    );
    final camera = fitResultCamera(
      map: _small,
      bounds: r.box!,
      padding: _padding,
    );
    expect(camera.zoom, lessThan(0));
  });

  test('the top keeps the pin head before the bottom keeps its padding', () {
    final r = _result(
      const GeoPoint(-33.87, 151.21),
      const GeoPoint(35.68, 139.69),
    );
    // A zoom floor that forces the squeeze.
    final camera = fitResultCamera(
      map: _small,
      bounds: r.box!,
      padding: _padding,
      minZoom: -0.3,
    );
    final ys = [
      for (final p in r.pins) projectOnResultCamera(p, camera, _small).dy,
    ];
    final highest = ys.reduce((a, b) => a < b ? a : b);
    expect(highest - resultPinHeight, greaterThanOrEqualTo(0));
  });

  test('close points: the wanted padding is kept around them', () {
    final r = _result(
      const GeoPoint(41.01, 28.98),
      const GeoPoint(39.93, 32.86),
    );
    final camera = fitResultCamera(
      map: _large,
      bounds: r.box!,
      padding: _padding,
    );
    for (final p in r.pins) {
      final s = projectOnResultCamera(p, camera, _large);
      expect(s.dy, greaterThanOrEqualTo(_padding.top - 0.5));
      expect(s.dy, lessThanOrEqualTo(_large.height - _padding.bottom + 0.5));
    }
  });

  test('the same point: the pin is whole, a fixed zoom', () {
    const p = GeoPoint(41, 29);
    final camera = fitResultCamera(
      map: _small,
      bounds: const MapBounds(south: 41, west: 29, north: 41, east: 29),
      padding: _padding,
    );
    expect(camera.zoom, 6);
    _expectPinsInside(camera, const [p], _small, 'same point');
  });

  group('pins stay clear of the map buttons (A12.3)', () {
    const reserved = MapReservedAreas.result;
    // The caption padding with Barlow in Chrome: the pills are narrower
    // than with the test font, the side padding only ~48 px.
    final chrome = _padding.copyWith(left: 48, right: 64);
    final eastWest = <String, (GeoPoint, GeoPoint)>{
      'east of the Caspian – Yokohama': (
        const GeoPoint(39.5, 58.0), // guess: Turkmenistan
        const GeoPoint(35.44, 139.64), // answer: Yokohama
      ),
      'Yokohama – east of the Caspian': (
        const GeoPoint(35.44, 139.64),
        const GeoPoint(39.5, 58.0),
      ),
      'Lisbon – Beijing': (
        const GeoPoint(38.72, -9.14),
        const GeoPoint(39.9, 116.4),
      ),
      'New York – Los Angeles': (
        const GeoPoint(40.71, -74.0),
        const GeoPoint(34.05, -118.24),
      ),
      'Tokyo – Australia': (
        const GeoPoint(-33.87, 151.21),
        const GeoPoint(35.68, 139.69),
      ),
      'Istanbul – Ankara': (
        const GeoPoint(41.01, 28.98),
        const GeoPoint(39.93, 32.86),
      ),
    };

    for (final entry in eastWest.entries) {
      for (final map in [_small, _phone, _large]) {
        for (final padding in [_padding, chrome]) {
          test(
            '${entry.key} on ${map.width}x${map.height}, ${padding.left}',
            () {
              final (guess, at) = entry.value;
              final r = _result(guess, at);
              final camera = fitResultCamera(
                map: map,
                bounds: r.box!,
                padding: padding,
                pins: r.pins,
                reserved: reserved,
              );
              _expectPinsInside(camera, r.pins, map, entry.key);
              for (final p in r.pins) {
                final s = projectOnResultCamera(p, camera, map);
                final pin = Rect.fromLTRB(
                  s.dx - 16,
                  s.dy - resultPinHeight,
                  s.dx + 16,
                  s.dy,
                );
                for (final button in reserved.rectsIn(map).take(2)) {
                  expect(
                    pin.overlaps(button),
                    isFalse,
                    reason: '${entry.key}: pin $p ($pin) under $button',
                  );
                }
              }
            },
          );
        }
      }
    }

    test('without the buttons the guess pin lands under "enlarge"', () {
      // The case seen in Chrome: the plain fit puts it there.
      final r = _result(
        const GeoPoint(39.5, 58.0),
        const GeoPoint(35.44, 139.64),
      );
      final camera = fitResultCamera(
        map: _small,
        bounds: r.box!,
        padding: chrome,
      );
      final s = projectOnResultCamera(r.pins.first, camera, _small);
      final pin = Rect.fromLTRB(
        s.dx - 16,
        s.dy - resultPinHeight,
        s.dx + 16,
        s.dy,
      );
      expect(pin.overlaps(reserved.rectsIn(_small).first), isTrue);
    });
  });

  group('no pin tip behind the attribution (A12.4b)', () {
    const buenosAires = GeoPoint(-34.6, -58.38);
    final guesses = <String, GeoPoint>{
      'Istanbul': const GeoPoint(41.01, 28.98),
      'New York': const GeoPoint(40.71, -74.0),
      'Madrid': const GeoPoint(40.4, -3.7),
      'Lima': const GeoPoint(-12.05, -77.04),
      'Cape Town': const GeoPoint(-33.92, 18.42),
    };
    const areas = <String, (Size, double, MapReservedAreas)>{
      'small desktop': (_small, 0, MapReservedAreas.resultNoZoom),
      'small 1920x910': (Size(470, 190), 0, MapReservedAreas.resultNoZoom),
      'phone': (Size(390, 212), 0, MapReservedAreas.resultPhone),
      'enlarged': (_large, 52, MapReservedAreas.result),
    };
    for (final g in guesses.entries) {
      for (final a in areas.entries) {
        test('${g.key} – Buenos Aires on ${a.key}', () {
          final (map, controls, reserved) = a.value;
          final r = _result(g.value, buenosAires);
          final camera = fitResultCamera(
            map: map,
            bounds: r.box!,
            padding: resultFitPadding(
              captions: const ['Tahminin', 'Gerçek'],
              controlsWidth: controls,
              attributionHeight: 18,
            ),
            pins: r.pins,
            reserved: reserved,
          );
          _expectPinsInside(camera, r.pins, map, a.key);
          final label = reserved.attributionIn(map)!;
          for (final p in r.pins) {
            final tip = projectOnResultCamera(p, camera, map);
            final pin = Rect.fromLTRB(
              tip.dx - resultPinWidth / 2,
              tip.dy - resultPinHeight,
              tip.dx + resultPinWidth / 2,
              tip.dy,
            );
            expect(pin.overlaps(label), isFalse, reason: '$p $pin $label');
          }
        });
      }
    }
  });

  group('one world, each pin once (A12.3)', () {
    final pairs = <String, (GeoPoint, GeoPoint)>{
      'Turkey – Sydney': (
        const GeoPoint(39.0, 35.0),
        const GeoPoint(-33.87, 151.21),
      ),
      'Norway – New Zealand': (
        const GeoPoint(60.39, 5.32), // Bergen
        const GeoPoint(-41.29, 174.78), // Wellington
      ),
      'east of the Caspian – Yokohama': (
        const GeoPoint(40.0, 58.0),
        const GeoPoint(35.44, 139.64),
      ),
      'Tokyo – Los Angeles (date line)': (
        const GeoPoint(35.68, 139.69),
        const GeoPoint(34.05, -118.24),
      ),
      'Senegal – England': (
        const GeoPoint(14.72, -17.47),
        const GeoPoint(51.51, -0.13),
      ),
    };
    // The small desktop map has no +/- column any more.
    final smallPadding = resultFitPadding(
      captions: const ['Tahminin', 'Gerçek'],
      controlsWidth: 0,
      attributionHeight: 18,
    );
    final sizes = <String, (Size, EdgeInsets, MapReservedAreas)>{
      'small desktop': (_small, smallPadding, MapReservedAreas.resultNoZoom),
      'small 1920x910': (
        const Size(470, 190),
        smallPadding,
        MapReservedAreas.resultNoZoom,
      ),
      'phone': (_phone, _padding, MapReservedAreas.result),
      'enlarged': (_large, _padding, MapReservedAreas.result),
    };
    // Where the rule "at most one world wide" cannot hold together with
    // "both pins whole": the points span more north–south than the map has
    // room for at the one-world zoom. Both pins whole wins (see the doc of
    // fitResultCamera).
    const relaxed = {
      ('Norway – New Zealand', 'small desktop'),
      ('Norway – New Zealand', 'small 1920x910'),
    };

    for (final pair in pairs.entries) {
      for (final size in sizes.entries) {
        test('${pair.key} on ${size.key}', () {
          final (guess, at) = pair.value;
          final (map, padding, reserved) = size.value;
          final r = _result(guess, at);
          final camera = fitResultCamera(
            map: map,
            bounds: r.box!,
            padding: padding,
            pins: r.pins,
            reserved: reserved,
          );
          final what = '${pair.key} / ${size.key}';
          _expectPinsInside(camera, r.pins, map, what);
          expect(
            worldCopiesClear(pins: r.pins, camera: camera, map: map),
            isTrue,
            reason: '$what: a pin shows twice ($camera)',
          );
          if (!relaxed.contains((pair.key, size.key))) {
            expect(
              camera.zoom,
              greaterThanOrEqualTo(oneWorldZoom(map.width) - 1e-9),
              reason: '$what: wider than one world ($camera)',
            );
          }
        });
      }
    }

    test('the relaxed case really cannot fit at one world', () {
      final (guess, at) = pairs['Norway – New Zealand']!;
      final r = _result(guess, at);
      final camera = fitResultCamera(
        map: _small,
        bounds: r.box!,
        padding: smallPadding,
        pins: r.pins,
        reserved: MapReservedAreas.resultNoZoom,
        minZoom: oneWorldZoom(_small.width),
      );
      final ys = r.pins
          .map((p) => projectOnResultCamera(p, camera, _small).dy)
          .toList();
      final cut = ys.any(
        (y) => y - resultPinHeight < -0.5 || y > _small.height + 0.5,
      );
      expect(cut, isTrue);
    });
  });
}
