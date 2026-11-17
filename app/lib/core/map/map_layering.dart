/// Drawing order on the result map (A5.4 browser fix).
///
/// Style layers: the line layers (light halo, dark core) and the acceptance
/// ring are inserted BELOW the symbol layer that holds the pins and captions
/// (`addLineLayer(belowLayerId: <symbol layer>)`), so nothing runs through a
/// label. Inside the symbol layer the sort key (`zIndex`) decides: a higher
/// key is drawn on top; symbols may overlap freely.
abstract final class MapLayering {
  /// Pins (guess, answer).
  static const int pinZ = 0;

  /// Captions above the pins ("Tahminin · …", "Gerçek · …").
  static const int captionZ = 1;

  /// The distance pill on the line, topmost.
  static const int distancePillZ = 2;

  /// The line layers sit below the symbol layer.
  static const bool lineBelowSymbols = true;
}
