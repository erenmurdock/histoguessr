import 'geo_circle.dart';
import 'geo_point.dart';

/// Result view data: where the answer is, and the optional accepted radius.
class WhereResult {
  const WhereResult({required this.correct, this.acceptanceRadiusKm});

  final GeoPoint correct;
  final double? acceptanceRadiusKm;
}

/// What the map should show for a state: markers, line, ring, camera fit.
class GuessMapOverlay {
  const GuessMapOverlay({
    this.guess,
    this.correct,
    this.line,
    this.acceptanceRing,
    this.fitBounds,
    this.focusPoint,
  });

  final GeoPoint? guess;
  final GeoPoint? correct;

  /// Guess to correct, only when both exist.
  final List<GeoPoint>? line;

  /// Closed ring around the correct point.
  final List<GeoPoint>? acceptanceRing;

  /// Box that fits everything in the result view (null in guess mode).
  final MapBounds? fitBounds;

  /// Result view with nothing to fit but the correct point (no guess, no ring).
  final GeoPoint? focusPoint;

  bool get isResult => correct != null;
}

/// Pure state -> overlay mapping, shared by the real map and test fakes.
///
/// Guess mode ([result] null): only the player's pin. Result mode: guess pin
/// (if any), correct point, a line between them, the acceptance ring (radius
/// > 0) and a box that fits all of it.
GuessMapOverlay buildMapOverlay({GeoPoint? selected, WhereResult? result}) {
  if (result == null) return GuessMapOverlay(guess: selected);

  final radius = result.acceptanceRadiusKm;
  final ring = (radius != null && radius > 0)
      ? geoCirclePolygon(result.correct, radius)
      : null;
  final line = selected == null ? null : [selected, result.correct];

  final points = <GeoPoint>[result.correct, ?selected, ...?ring];
  final box = MapBounds.around(points);
  final fit = box.south < box.north && box.west < box.east ? box : null;

  return GuessMapOverlay(
    guess: selected,
    correct: result.correct,
    line: line,
    acceptanceRing: ring,
    fitBounds: fit,
    focusPoint: fit == null ? result.correct : null,
  );
}
