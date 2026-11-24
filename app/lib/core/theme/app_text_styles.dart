import 'package:flutter/painting.dart';

import 'app_colors.dart';

abstract final class AppTextStyles {
  static const String fontFamilyDisplay = 'Fraunces';
  static const String fontFamilyBody = 'Inter';

  static const TextStyle display = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontWeight: FontWeight.w700,
    fontSize: 64,
    height: 1.05,
    letterSpacing: -1,
    color: AppColors.textPrimary,
  );
  static const TextStyle headline1 = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontWeight: FontWeight.w700,
    fontSize: 48,
    height: 1.1,
    color: AppColors.textPrimary,
  );
  static const TextStyle headline2 = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontWeight: FontWeight.w700,
    fontSize: 40,
    height: 1.15,
    color: AppColors.textPrimary,
  );
  static const TextStyle headline3 = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontWeight: FontWeight.w700,
    fontSize: 32,
    height: 1.2,
    color: AppColors.textPrimary,
  );

  /// "Game over" heading of the summary card (A5.5).
  static const TextStyle gameOverTitle = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontWeight: FontWeight.w700,
    fontSize: 36,
    height: 1.2,
    color: AppColors.textPrimary,
  );

  /// Admin page title (A8.1b): Fraunces 34/700.
  static const TextStyle adminTitle = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontWeight: FontWeight.w700,
    fontSize: 34,
    height: 1.15,
    color: AppColors.textPrimary,
  );

  static const TextStyle title1 = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontWeight: FontWeight.w700,
    fontSize: 26,
    height: 1.25,
    color: AppColors.textPrimary,
  );
  static const TextStyle title2 = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontWeight: FontWeight.w700,
    fontSize: 22,
    height: 1.3,
    color: AppColors.textPrimary,
  );
  static const TextStyle title3 = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontWeight: FontWeight.w700,
    fontSize: 20,
    height: 1.3,
    color: AppColors.textPrimary,
  );
  static const TextStyle scoreHero = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontWeight: FontWeight.w700,
    fontSize: 64,
    height: 1.0,
    fontFeatures: [FontFeature.tabularFigures()],
    color: AppColors.textPrimary,
  );

  /// Big year readout of the year slider (A5.1).
  static const TextStyle yearDisplay = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontWeight: FontWeight.w700,
    fontSize: 56,
    height: 1.0,
    fontFeatures: [FontFeature.tabularFigures()],
    color: AppColors.textPrimary,
  );

  /// Year readout of the mobile guess screen (A9.1a): Fraunces 52/700.
  static const TextStyle yearDisplayMobile = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontWeight: FontWeight.w700,
    fontSize: 52,
    height: 1.0,
    fontFeatures: [FontFeature.tabularFigures()],
    color: AppColors.textPrimary,
  );

  /// Round score of the mobile result screen (A9.1a): Fraunces 48/700.
  static const TextStyle scoreMobile = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontWeight: FontWeight.w700,
    fontSize: 48,
    height: 1.0,
    fontFeatures: [FontFeature.tabularFigures()],
    color: AppColors.accentLight,
  );

  /// Small year readout for short windows (A5.4 density tiny).
  static const TextStyle yearDisplayCompact = TextStyle(
    fontFamily: fontFamilyDisplay,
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
    fontWeight: FontWeight.w700,
    fontSize: 30,
    height: 1.0,
    fontFeatures: [FontFeature.tabularFigures()],
    color: AppColors.accentLight,
  );

  static const TextStyle bodyLarge = TextStyle(
    fontFamily: fontFamilyBody,
    fontWeight: FontWeight.w400,
    fontSize: 19,
    height: 1.55,
    color: AppColors.textPrimary,
  );
  static const TextStyle body = TextStyle(
    fontFamily: fontFamilyBody,
    fontWeight: FontWeight.w400,
    fontSize: 15,
    height: 1.55,
    color: AppColors.textPrimary,
  );
  static const TextStyle bodySmall = TextStyle(
    fontFamily: fontFamilyBody,
    fontWeight: FontWeight.w400,
    fontSize: 13,
    height: 1.5,
    color: AppColors.textPrimary,
  );
  static const TextStyle label = TextStyle(
    fontFamily: fontFamilyBody,
    fontWeight: FontWeight.w600,
    fontSize: 14,
    color: AppColors.textPrimary,
  );
  static const TextStyle labelSmall = TextStyle(
    fontFamily: fontFamilyBody,
    fontWeight: FontWeight.w600,
    fontSize: 13,
    color: AppColors.textPrimary,
  );

  /// Admin side-menu items (A8.1b): Inter 14, 500 / 600 when active.
  static const TextStyle adminNav = TextStyle(
    fontFamily: fontFamilyBody,
    fontWeight: FontWeight.w500,
    fontSize: 14,
    color: AppColors.textSecondary,
  );
  static const TextStyle adminNavActive = TextStyle(
    fontFamily: fontFamilyBody,
    fontWeight: FontWeight.w600,
    fontSize: 14,
    color: AppColors.textPrimary,
  );

  /// Admin form section title (A8.3c): Fraunces 20/700.
  static const TextStyle adminSectionTitle = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontWeight: FontWeight.w700,
    fontSize: 20,
    height: 1.2,
    color: AppColors.textPrimary,
  );

  /// Admin form field label (A8.3c): Inter 13/600.
  static const TextStyle adminFieldLabel = TextStyle(
    fontFamily: fontFamilyBody,
    fontWeight: FontWeight.w600,
    fontSize: 13,
    color: AppColors.textPrimary,
  );

  /// The "Admin" tag next to the menu logo (A8.1b): Inter 12/600.
  static const TextStyle adminBrandTag = TextStyle(
    fontFamily: fontFamilyBody,
    fontWeight: FontWeight.w600,
    fontSize: 12,
    color: AppColors.textMuted,
  );

  /// Image pool counters (A8.2b): Fraunces 28/700 and its "/ 300" suffix.
  static const TextStyle adminStatValue = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontWeight: FontWeight.w700,
    fontSize: 28,
    height: 1.2,
    color: AppColors.textPrimary,
  );
  static const TextStyle adminStatSuffix = TextStyle(
    fontFamily: fontFamilyBody,
    fontWeight: FontWeight.w500,
    fontSize: 16,
    color: AppColors.textMuted,
  );

  /// Admin table header cells: 12 px upper case, 0.5 letter spacing.
  static const TextStyle adminTableHead = TextStyle(
    fontFamily: fontFamilyBody,
    fontWeight: FontWeight.w600,
    fontSize: 12,
    letterSpacing: 0.5,
    color: AppColors.textMuted,
  );

  static const TextStyle button = TextStyle(
    fontFamily: fontFamilyBody,
    fontWeight: FontWeight.w700,
    fontSize: 16,
    color: AppColors.textPrimary,
  );
  static const TextStyle caption = TextStyle(
    fontFamily: fontFamilyBody,
    fontWeight: FontWeight.w400,
    fontSize: 12,
    color: AppColors.textPrimary,
  );
  static const TextStyle overline = TextStyle(
    fontFamily: fontFamilyBody,
    fontWeight: FontWeight.w700,
    fontSize: 12,
    letterSpacing: 1,
    color: AppColors.textPrimary,
  );
  static const TextStyle tiny = TextStyle(
    fontFamily: fontFamilyBody,
    fontWeight: FontWeight.w500,
    fontSize: 11,
    color: AppColors.textPrimary,
  );
}
