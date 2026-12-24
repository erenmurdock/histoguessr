import 'package:flutter/painting.dart';

import 'app_colors.dart';

abstract final class AppTextStyles {
  static const String fontFamilyDisplay = 'Barlow Condensed';
  static const String fontFamilyBody = 'Barlow';

  /// Cyrillic and Greek fallback (A12.1).
  static const List<String> fontFamilyFallback = ['InterFallback'];

  static const TextStyle display = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 72,
    height: 1.05,
    letterSpacing: -1,
    color: AppColors.textPrimary,
  );
  static const TextStyle headline1 = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 54,
    height: 1.1,
    color: AppColors.textPrimary,
  );
  static const TextStyle headline2 = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 46,
    height: 1.15,
    color: AppColors.textPrimary,
  );
  static const TextStyle headline3 = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 36,
    height: 1.2,
    color: AppColors.textPrimary,
  );

  /// "Game over" heading of the summary card (A5.5).
  static const TextStyle gameOverTitle = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 42,
    height: 1.2,
    color: AppColors.textPrimary,
  );

  /// Admin page title (A8.1b): Barlow Condensed.
  static const TextStyle adminTitle = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 40,
    height: 1.15,
    color: AppColors.textPrimary,
  );

  static const TextStyle title1 = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 29,
    height: 1.25,
    color: AppColors.textPrimary,
  );
  static const TextStyle title2 = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 26,
    height: 1.3,
    color: AppColors.textPrimary,
  );
  static const TextStyle title3 = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 24,
    height: 1.3,
    color: AppColors.textPrimary,
  );

  /// Card title for the tiny density level (A12.1): keeps a 650 px window
  /// free of page scrolling with the taller Barlow lines.
  static const TextStyle title3Compact = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 20,
    height: 1.3,
    color: AppColors.textPrimary,
  );
  static const TextStyle scoreHero = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 72,
    height: 1.0,
    fontFeatures: [FontFeature.tabularFigures()],
    color: AppColors.textPrimary,
  );

  /// Big year readout of the year slider (A5.1).
  static const TextStyle yearDisplay = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 64,
    height: 1.0,
    fontFeatures: [FontFeature.tabularFigures()],
    color: AppColors.textPrimary,
  );

  /// Year readout of the mobile guess screen (A9.1a): Barlow Condensed.
  static const TextStyle yearDisplayMobile = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 58,
    height: 1.0,
    fontFeatures: [FontFeature.tabularFigures()],
    color: AppColors.textPrimary,
  );

  /// Round score of the mobile result screen (A9.1a): Barlow Condensed.
  static const TextStyle scoreMobile = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 54,
    height: 1.0,
    fontFeatures: [FontFeature.tabularFigures()],
    color: AppColors.accentText,
  );

  /// Small year readout for short windows (A5.4 density tiny).
  static const TextStyle yearDisplayCompact = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 32,
    height: 1.0,
    fontFeatures: [FontFeature.tabularFigures()],
    color: AppColors.textPrimary,
  );

  /// Small round score for short windows (A5.4 density tiny): one line with
  /// its caption.
  static const TextStyle scoreCompact = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 34,
    height: 1.0,
    fontFeatures: [FontFeature.tabularFigures()],
    color: AppColors.accentText,
  );

  static const TextStyle bodyLarge = TextStyle(
    fontFamily: fontFamilyBody,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w500,
    fontSize: 20,
    height: 1.55,
    color: AppColors.textPrimary,
  );
  static const TextStyle body = TextStyle(
    fontFamily: fontFamilyBody,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w500,
    fontSize: 16,
    height: 1.55,
    color: AppColors.textPrimary,
  );
  static const TextStyle bodySmall = TextStyle(
    fontFamily: fontFamilyBody,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w500,
    fontSize: 15,
    height: 1.5,
    color: AppColors.textPrimary,
  );
  static const TextStyle label = TextStyle(
    fontFamily: fontFamilyBody,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w600,
    fontSize: 15,
    color: AppColors.textPrimary,
  );
  static const TextStyle labelSmall = TextStyle(
    fontFamily: fontFamilyBody,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w600,
    fontSize: 14,
    color: AppColors.textPrimary,
  );

  /// Admin side-menu items (A8.1b): Barlow.
  static const TextStyle adminNav = TextStyle(
    fontFamily: fontFamilyBody,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w500,
    fontSize: 15,
    color: AppColors.textSecondary,
  );
  static const TextStyle adminNavActive = TextStyle(
    fontFamily: fontFamilyBody,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w600,
    fontSize: 15,
    color: AppColors.textPrimary,
  );

  /// Admin form section title (A8.3c): Barlow Condensed.
  static const TextStyle adminSectionTitle = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 24,
    height: 1.2,
    color: AppColors.textPrimary,
  );

  /// Admin form field label (A8.3c): Barlow.
  static const TextStyle adminFieldLabel = TextStyle(
    fontFamily: fontFamilyBody,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w600,
    fontSize: 14,
    color: AppColors.textPrimary,
  );

  /// The "Admin" tag next to the menu logo (A8.1b): Barlow.
  static const TextStyle adminBrandTag = TextStyle(
    fontFamily: fontFamilyBody,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w600,
    fontSize: 13,
    color: AppColors.textMuted,
  );

  /// Image pool counters (A8.2b): Barlow Condensed and its "/ 300" suffix.
  static const TextStyle adminStatValue = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 32,
    height: 1.2,
    color: AppColors.textPrimary,
  );
  static const TextStyle adminStatSuffix = TextStyle(
    fontFamily: fontFamilyBody,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w500,
    fontSize: 17,
    color: AppColors.textMuted,
  );

  /// Admin table header cells: 12 px upper case, 0.5 letter spacing.
  static const TextStyle adminTableHead = TextStyle(
    fontFamily: fontFamilyBody,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w600,
    fontSize: 13,
    letterSpacing: 0.5,
    color: AppColors.textMuted,
  );

  static const TextStyle button = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 20,
    color: AppColors.textPrimary,
  );
  static const TextStyle caption = TextStyle(
    fontFamily: fontFamilyBody,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w500,
    fontSize: 13,
    color: AppColors.textPrimary,
  );
  static const TextStyle overline = TextStyle(
    fontFamily: fontFamilyBody,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 13,
    letterSpacing: 1,
    color: AppColors.textPrimary,
  );
  static const TextStyle tiny = TextStyle(
    fontFamily: fontFamilyBody,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w500,
    fontSize: 13,
    color: AppColors.textPrimary,
  );

  /// Flip board digits: dock year (A12.2).
  static const TextStyle flapLarge = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 126,
    height: 1.0,
    fontFeatures: [FontFeature.tabularFigures()],
    color: AppColors.flapText,
  );

  /// Flip board digits: dock year, short or narrow window.
  static const TextStyle flapCompact = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 92,
    height: 1.0,
    fontFeatures: [FontFeature.tabularFigures()],
    color: AppColors.flapText,
  );

  /// Flip board digits: phone year.
  static const TextStyle flapPhone = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 110,
    height: 1.0,
    fontFeatures: [FontFeature.tabularFigures()],
    color: AppColors.flapText,
  );

  /// Flip board digits: phone year, short window.
  static const TextStyle flapPhoneCompact = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 80,
    height: 1.0,
    fontFeatures: [FontFeature.tabularFigures()],
    color: AppColors.flapText,
  );

  /// Flip board digits: phone year, held sideways.
  static const TextStyle flapPhoneTiny = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 50,
    height: 1.0,
    fontFeatures: [FontFeature.tabularFigures()],
    color: AppColors.flapText,
  );

  /// Flip board digits: score and time over the photo.
  static const TextStyle flapSmall = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 28,
    height: 1.0,
    fontFeatures: [FontFeature.tabularFigures()],
    color: AppColors.onDock,
  );

  /// Flip board digits: phone top row.
  static const TextStyle flapPhoneSmall = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 21,
    height: 1.0,
    fontFeatures: [FontFeature.tabularFigures()],
    color: AppColors.onDock,
  );

  /// Era (MS / MÖ) next to the dock year.
  static const TextStyle dockEra = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 31,
    height: 1.0,
    color: AppColors.onDock,
  );

  /// "Ne zaman?" on the dock and phone tabs.
  static const TextStyle dockTitle = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 29,
    height: 1.1,
    color: AppColors.onDock,
  );

  /// 72 / 62 px main action ("Tahmin et", "Sonraki tur").
  static const TextStyle heroButton = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 32,
    height: 1.0,
    color: AppColors.onAccent,
  );

  /// Word mark in the photo overlay box.
  static const TextStyle overlayLogo = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 31,
    height: 1.0,
    color: AppColors.textPrimary,
  );

  /// Year step buttons (-10 / -1 / +1 / +10).
  static const TextStyle dockStep = TextStyle(
    fontFamily: fontFamilyBody,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 17,
    color: AppColors.onDock,
  );

  /// Year scale labels under the dock slider.
  static const TextStyle dockScaleLabel = TextStyle(
    fontFamily: fontFamilyBody,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w600,
    fontSize: 14,
    color: AppColors.onDockMuted,
  );

  /// "Puan" / "Süre" captions and photo controls.
  static const TextStyle overlayLabel = TextStyle(
    fontFamily: fontFamilyBody,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 16,
    color: AppColors.textPrimary,
  );

  /// Round number inside a round box.
  static const TextStyle roundBox = TextStyle(
    fontFamily: fontFamilyBody,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 18,
    color: AppColors.textSecondary,
  );

  /// Map attribution (A12.2): the only text below 13 px; the full
  /// credit must fit on the smallest map card.
  static const TextStyle mapAttribution = TextStyle(
    fontFamily: fontFamilyBody,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w500,
    fontSize: 11,
    height: 1.25,
    color: AppColors.textSecondary,
  );

  /// Round number inside a phone round box.
  static const TextStyle roundBoxPhone = TextStyle(
    fontFamily: fontFamilyBody,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 15,
    color: AppColors.textSecondary,
  );

  /// Cost on the dock's hint button ("−500").
  static const TextStyle dockHint = TextStyle(
    fontFamily: fontFamilyBody,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 18,
    color: AppColors.textPrimary,
  );

  /// Countdown in the yellow chip of the phone top row.
  static const TextStyle phoneTime = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 23,
    height: 1.0,
    fontFeatures: [FontFeature.tabularFigures()],
    color: AppColors.onAccent,
  );

  /// "Ne zaman?" / "Nerede?" phone tabs (colour set per state).
  static const TextStyle phoneTab = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 23,
    height: 1.0,
    color: AppColors.onDock,
  );

  /// Era (MS / MÖ) next to the phone year.
  static const TextStyle phoneEra = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 27,
    height: 1.0,
    color: AppColors.onDock,
  );

  /// Place text under the phone map card.
  static const TextStyle phonePlace = TextStyle(
    fontFamily: fontFamilyBody,
    fontFamilyFallback: fontFamilyFallback,
    fontWeight: FontWeight.w700,
    fontSize: 15,
    color: AppColors.textPrimary,
  );
}
