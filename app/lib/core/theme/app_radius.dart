/// Corner radii by role (A12.1, `docs/design/pastpin/TASARIM.md`): sharp-ish
/// corners, flat buttons.
abstract final class AppRadius {
  /// Cards, panels, dialogs, photo and map frames.
  static const double card = 8;

  /// Buttons and icon buttons.
  static const double button = 8;

  /// Text inputs.
  static const double input = 6;

  /// Small boxes: chips, badges, pills, tags, check boxes, small tiles.
  static const double small = 5;

  /// Flip board digit (A12.2) and its small variant.
  static const double flap = 5;
  static const double flapSmall = 3;

  /// Fully rounded: ONLY slider tracks, progress / score bars, scrollbar
  /// thumbs, and circles (avatars, dots).
  static const double pill = 999;

  static const List<double> all = [
    card,
    button,
    input,
    small,
    flap,
    flapSmall,
    pill,
  ];
}
