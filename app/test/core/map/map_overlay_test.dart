import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/map/geo_point.dart';
import 'package:histoguessr/core/map/map_overlay.dart';

void main() {
  const guess = GeoPoint(41.0, 29.0);
  const correct = GeoPoint(39.9, 32.8);

  test('guess mode without a pin is empty', () {
    final o = buildMapOverlay();
    expect(o.guess, isNull);
    expect(o.isResult, isFalse);
    expect(o.line, isNull);
    expect(o.fitBounds, isNull);
  });

  test('guess mode with a pin shows only the pin', () {
    final o = buildMapOverlay(selected: guess);
    expect(o.guess, guess);
    expect(o.correct, isNull);
    expect(o.line, isNull);
    expect(o.acceptanceRing, isNull);
    expect(o.isResult, isFalse);
  });

  test('result mode shows both, the line and a fitting box', () {
    final o = buildMapOverlay(
      selected: guess,
      result: const WhereResult(correct: correct),
    );
    expect(o.isResult, isTrue);
    expect(o.guess, guess);
    expect(o.correct, correct);
    expect(o.line, [guess, correct]);
    expect(o.acceptanceRing, isNull);
    final b = o.fitBounds!;
    expect(b.south, 39.9);
    expect(b.north, 41.0);
    expect(b.west, 29.0);
    expect(b.east, 32.8);
    expect(o.focusPoint, isNull);
  });

  test('acceptance ring is added and widens the fit box', () {
    final o = buildMapOverlay(
      selected: guess,
      result: const WhereResult(correct: correct, acceptanceRadiusKm: 200),
    );
    expect(o.acceptanceRing, isNotNull);
    expect(o.acceptanceRing!.first, o.acceptanceRing!.last);
    final b = o.fitBounds!;
    expect(b.south, lessThan(39.9));
    expect(b.east, greaterThan(32.8));
  });

  test('zero radius gives no ring', () {
    final o = buildMapOverlay(
      selected: guess,
      result: const WhereResult(correct: correct, acceptanceRadiusKm: 0),
    );
    expect(o.acceptanceRing, isNull);
  });

  test('result without a guess or ring focuses on the correct point', () {
    final o = buildMapOverlay(result: const WhereResult(correct: correct));
    expect(o.guess, isNull);
    expect(o.line, isNull);
    expect(o.fitBounds, isNull);
    expect(o.focusPoint, correct);
  });

  test('result without a guess but with a ring fits the ring', () {
    final o = buildMapOverlay(
      result: const WhereResult(correct: correct, acceptanceRadiusKm: 100),
    );
    expect(o.line, isNull);
    expect(o.fitBounds, isNotNull);
    expect(o.focusPoint, isNull);
  });

  test('result mode: the straight line and the captions', () {
    final o = buildMapOverlay(
      selected: guess,
      result: const WhereResult(
        correct: correct,
        guessLabel: 'Tahminin',
        correctLabel: 'Gerçek · Ankara',
        distanceLabel: '≈ 329 km',
      ),
    );
    expect(o.linePath, hasLength(2));
    expect(o.linePath!.first, guess);
    expect(o.linePath!.last.lat, correct.lat);
    expect(o.linePath!.last.lng, closeTo(correct.lng, 1e-9));
    expect(o.guessLabel, 'Tahminin');
    expect(o.correctLabel, 'Gerçek · Ankara');
    expect(o.distanceLabel, '≈ 329 km');
  });

  test('no guess: no path and no distance label', () {
    final o = buildMapOverlay(
      result: const WhereResult(correct: correct, distanceLabel: '≈ 1 km'),
    );
    expect(o.linePath, isNull);
    expect(o.distanceLabel, isNull);
  });

  test('across the antimeridian the fit box stays small', () {
    final o = buildMapOverlay(
      selected: const GeoPoint(10, 179),
      result: const WhereResult(correct: GeoPoint(5, -178)),
    );
    final b = o.fitBounds!;
    expect(b.east - b.west, lessThan(10)); // not ~357 degrees
    expect(o.linePath!.last.lng, closeTo(182, 1e-9));
  });
}
