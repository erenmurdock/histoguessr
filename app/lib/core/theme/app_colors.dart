import 'package:flutter/painting.dart';

/// Single source of truth for all colors (A12.1: PastPin light theme,
/// `docs/design/pastpin/TASARIM.md`).
///
/// Light page, white cards, dark navy bands. The yellow [accent] is a FILL
/// only (primary button, selected item, markers): on a light ground it is
/// never a text, icon or thin-line colour (1.63 on white). Use [accentText]
/// for links, active navigation, focus rings, highlighted text and icons.
abstract final class AppColors {
  static const Color background = Color(0xFFE6EBF4);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceRaised = Color(0xFFF3F6FB);

  /// Decorative edge (cards, dividers).
  static const Color border = Color(0xFFD3DAE8);

  /// Edge of inputs and controls: >= 3 on background, surface and raised.
  static const Color borderStrong = Color(0xFF717FA1);

  /// Yellow fill: primary button, selected item, game pin. Never text.
  static const Color accent = Color(0xFFF6C445);

  /// Hover fill of an accent surface (primary button). Never text.
  static const Color accentLight = Color(0xFFF9D470);

  /// Text and icons on [accent].
  static const Color onAccent = Color(0xFF111D3F);

  /// Accent for text, icons, links, focus rings, active navigation and
  /// selected edges on a light ground.
  static const Color accentText = Color(0xFF172A5C);

  static const Color textPrimary = Color(0xFF111D3F);
  static const Color textSecondary = Color(0xFF475480);
  static const Color textMuted = Color(0xFF586385);
  static const Color danger = Color(0xFFA8321B);
  static const Color success = Color(0xFF1B7246);

  /// Edge of an unselected option tile (A12.4b): decorative, the selected
  /// tile is told apart by its yellow fill and dark edge.
  static const Color tileBorder = Color(0xFFB4C0D8);

  /// Edge of white page buttons and text fields (A12.4b).
  static const Color fieldBorder = Color(0xFF7C8AAB);

  /// Navy band (bottom bar, hero area) and its raised secondary button.
  static const Color dock = Color(0xFF172A5C);
  static const Color dockRaised = Color(0xFF2A407C);
  static const Color onDock = Color(0xFFFFFFFF);

  /// Secondary text on [dock], [film] and [scoreCardBackground].
  static const Color onDockMuted = Color(0xFFB9C6E4);

  /// Slider track on [dock] (>= 3 on dock).
  static const Color track = Color(0xFF637BB8);

  /// Film strip, behind a photo, footer.
  static const Color film = Color(0xFF0C1530);

  /// Dark layer over a photo (caption fade, badges, tour veil, full-screen
  /// photo backdrop). Text on it uses [onDock].
  static const Color scrim = film;

  /// Flip board (A12.2).
  static const Color flap = Color(0xFFFFFFFF);
  static const Color flapText = Color(0xFF111D3F);
  static const Color flapSplit = Color(0xFFCDD4E3);

  /// Played round box (A12.2).
  static const Color roundDone = Color(0xFFA9C3E6);

  /// Actual location pin and actual-year mark; text on it is [onMarker].
  static const Color marker = Color(0xFFE4573D);
  static const Color onMarker = Color(0xFF111D3F);

  /// Navy ground of the score squares (score card, Daily result rows).
  static const Color scoreCardBackground = Color(0xFF111D3F);

  /// Fallback (PMTiles) map style only.
  static const Color mapSea = Color(0xFF9CC4FF);
  static const Color mapLand = Color(0xFFFFFFFF);
  static const Color mapLandStroke = Color(0xFF1C3FA8);

  /// QR code (A8.1b): scanners need plain black modules on a white field,
  /// whatever the theme.
  static const Color qrBackground = Color(0xFFFFFFFF);
  static const Color qrForeground = Color(0xFF000000);

  /// Not-yet-played round dot.
  static const Color inactive = Color(0xFFC3CBDC);

  /// Fill of the neutral "Draft" badge in the admin image table (A8.2b).
  static const Color badgeDraft = Color(0xFFE6EBF4);

  /// Result map line (A5.4): a dark core with a white halo reads on the light
  /// map style as well as on dark areas.
  static const Color resultLine = textPrimary;
  static const Color resultLineHalo = Color(0xFFFFFFFF);

  /// Score squares, drawn on [scoreCardBackground].
  static const Color scoreHigh = Color(0xFFF6C445);
  static const Color scoreMid = Color(0xFFA9C3E6);
  static const Color scoreLow = Color(0xFF5A72B0);
  static const Color scoreNone = Color(0xFF34416B);

  /// Maps a round score to its level color.
  static Color scoreLevelColor(int score) {
    if (score >= 4000) return scoreHigh;
    if (score >= 2500) return scoreMid;
    if (score >= 1000) return scoreLow;
    return scoreNone;
  }
}
