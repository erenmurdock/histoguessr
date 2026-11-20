import 'package:flutter/painting.dart';

/// Single source of truth for all colors.
abstract final class AppColors {
  static const Color background = Color(0xFF15120E);
  static const Color surface = Color(0xFF1F1A14);
  static const Color surfaceRaised = Color(0xFF2A2116);
  static const Color border = Color(0xFF3A3127);
  static const Color borderStrong = Color(0xFF5A4527);
  static const Color accent = Color(0xFFE3A945);
  static const Color accentLight = Color(0xFFF0C072);
  static const Color onAccent = Color(0xFF1A140C);
  static const Color textPrimary = Color(0xFFEFE7D6);
  static const Color textSecondary = Color(0xFFCFC4AE);
  static const Color textMuted = Color(0xFFB5A88F);
  static const Color danger = Color(0xFFEE8F7E);
  static const Color success = Color(0xFF8FCB8B);
  static const Color mapSea = Color(0xFF1E2A2A);
  static const Color mapLand = Color(0xFF5C4D38);
  static const Color mapLandStroke = Color(0xFF7A6648);
  static const Color shadow = Color(0xFF000000);

  /// QR code (A8.1b): scanners need plain black modules on a white field,
  /// whatever the theme.
  static const Color qrBackground = Color(0xFFFFFFFF);
  static const Color qrForeground = Color(0xFF000000);
  static const Color inactive = Color(0xFF4A3F32);

  /// Fill of the neutral "Draft" badge in the admin image table (A8.2b).
  static const Color badgeDraft = Color(0xFF2C2620);

  /// Result map line (A5.4): a dark core with a light halo reads on the light
  /// Liberty style as well as on dark areas.
  static const Color resultLine = background;
  static const Color resultLineHalo = Color(0xFFFFFFFF);

  static const Color scoreHigh = Color(0xFFE3A945);
  static const Color scoreMid = Color(0xFFA57E3C);
  static const Color scoreLow = Color(0xFF6A5132);
  static const Color scoreNone = Color(0xFF3A3127);

  /// Maps a round score to its level color.
  static Color scoreLevelColor(int score) {
    if (score >= 4000) return scoreHigh;
    if (score >= 2500) return scoreMid;
    if (score >= 1000) return scoreLow;
    return scoreNone;
  }
}
