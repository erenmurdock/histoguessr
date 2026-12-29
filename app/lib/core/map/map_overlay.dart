import 'geo_circle.dart';
import 'geo_point.dart';
import 'mercator_line.dart';
import 'player_pins.dart';

/// Result view data: where the answer is, and the optional accepted radius.
class WhereResult {
  const WhereResult({
    required this.correct,
    this.acceptanceRadiusKm,
    this.guessLabel,
    this.correctLabel,
    this.distanceLabel,
  });

  final GeoPoint correct;
  final double? acceptanceRadiusKm;

  /// Already-localized texts drawn on the map (A5.4): the pin captions
  /// ("Tahminin · Ankara", "Gerçek · İstanbul") and the distance pill in the
  /// middle of the line ("≈ 329 km"). Null = not drawn.
  final String? guessLabel;
  final String? correctLabel;
  final String? distanceLabel;
}

/// What the map should show for a state: markers, line, ring, camera fit.
class GuessMapOverlay {
  const GuessMapOverlay({
    this.guess,
    this.correct,
    this.line,
    this.linePath,
    this.acceptanceRing,
    this.fitBounds,
    this.focusPoint,
    this.guessLabel,
    this.correctLabel,
    this.distanceLabel,
    this.players = const [],
  });

  /// Everybody's guess in a friends' room (A13.6), the closest first. Empty =
  /// the map of a single player, with [guess], [linePath] and their captions.
  /// With players those stay null: my own guess is one of the pins.
  final List<PlayerPin> players;

  final GeoPoint? guess;
  final GeoPoint? correct;

  /// Guess to correct, only when both exist.
  final List<GeoPoint>? line;

  /// The same line as a straight screen line (A5.4): two points, the second
  /// one unwrapped across the antimeridian (short way). This is what the map
  /// draws.
  final List<GeoPoint>? linePath;

  /// Closed ring around the correct point.
  final List<GeoPoint>? acceptanceRing;

  /// Box that fits everything in the result view (null in guess mode).
  final MapBounds? fitBounds;

  /// Result view with nothing to fit but the correct point (no guess, no ring).
  final GeoPoint? focusPoint;

  /// Captions of the two pins and of the line (see [WhereResult]).
  final String? guessLabel;
  final String? correctLabel;
  final String? distanceLabel;

  bool get isResult => correct != null || players.isNotEmpty;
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
  final path = selected == null ? null : straightLine(selected, result.correct);

  // Across the antimeridian the line's last longitude is unwrapped (181
  // instead of -179); the correct point and the ring follow so the fit box
  // stays small instead of spanning the world.
  final shift = path == null ? 0.0 : path.last.lng - result.correct.lng;
  GeoPoint shifted(GeoPoint p) =>
      shift == 0 ? p : GeoPoint(p.lat, p.lng + shift);
  final points = <GeoPoint>[
    shifted(result.correct),
    ?selected,
    ...?ring?.map(shifted),
  ];
  final box = MapBounds.around(points);
  final fit = box.south < box.north && box.west < box.east ? box : null;

  return GuessMapOverlay(
    guess: selected,
    correct: result.correct,
    line: line,
    linePath: path,
    acceptanceRing: ring,
    fitBounds: fit,
    focusPoint: fit == null ? result.correct : null,
    guessLabel: result.guessLabel,
    correctLabel: result.correctLabel,
    distanceLabel: selected == null ? null : result.distanceLabel,
  );
}
