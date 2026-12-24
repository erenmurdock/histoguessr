abstract final class AppOpacity {
  static const double disabled = 0.4;
  static const double overlay = 0.85;
  static const double captionFade = 0.94;
  static const double halo = 0.25;
  static const double subLabel = 0.8;

  /// Light halo under the result line (A5.4).
  static const double resultLineHalo = 0.65;

  /// Fill of the acceptance-radius ring in the admin location editor
  /// (A8.3c-2a).
  static const double adminRingFill = 0.2;

  /// Split line across the small (dark) flip leaves (A12.2).
  static const double flapSplitOnDark = 0.22;

  /// Darkening over the blurred photo copy beside a contained photo (A12.2).
  static const double photoBackdropScrim = 0.55;

  /// Light band that slowly crosses a dark frame while its photo is still
  /// on the way (A12.3): faint, so the frame does not stand plain black.
  static const double filmWaitSweep = 0.07;
}
