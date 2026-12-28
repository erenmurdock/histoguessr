import 'package:flutter/painting.dart';

import 'app_colors.dart';
import 'app_text_styles.dart';

/// Measures of the A12.4b pages (free play setup, daily, game over, profile,
/// sign in; `docs/design/pastpin/kalan_ekranlar/`). `phone` = window
/// narrower than [AppPageSizes.wideBreakpoint].
abstract final class AppPageSizes {
  /// Two-column (desktop) pages from this width on.
  static const double wideBreakpoint = 900;

  /// Content: window width minus 2 x [sideDesktop], at most this wide.
  static const double maxWidth = 1680;
  static const double sideDesktop = 48;
  static const double sidePhone = 18;

  // ---- top bar + film holes --------------------------------------------------
  static const double headerHeight = 66;
  static const double headerHeightPhone = 58;
  static const double logo = 32;
  static const double logoPhone = 28;
  static const double headerTitlePhone = 24;
  static const double navText = 16;
  static const double navTextPhone = 15;
  static const double navPadding = 14;
  static const double navPaddingPhone = 6;
  static const double outlineWidth = 2;
  static const double holesHeight = 28;
  static const double avatarRing = 3;

  // ---- option tiles ------------------------------------------------------------
  static const double tileMinHeight = 56;
  static const double tileMinHeightPhone = 54;
  static const double tileMinHeightRow = 48;
  static const double tileGap = 8;
  static const double tileText = 18.5;
  static const double tileTextTall = 21;
  static const double tileTextPhone = 16.5;
  static const double tileTextSmall = 14.5;
  static const double tileSub = 13.5;

  /// Tile labels of a row shrink together down to this, never below.
  static const double tileTextMin = 14;

  /// Narrower phones: regions stand three in a row, since four tiles leave
  /// "Okyanusya" no room even at [tileTextMin].
  static const double playSmallPhone = 380;

  // ---- page buttons ------------------------------------------------------------
  static const double buttonHeight = 68;
  static const double buttonText = 30;
  static const double buttonNavyHeight = 56;
  static const double buttonNavyText = 22;
  static const double buttonOutlineHeight = 50;
  static const double buttonOutlineText = 21;

  /// Widest message on a film page.
  static const double notice = 480;

  /// Side column of the game skeleton on a phone held sideways.
  static const double skeletonSidePhone = 300;

  /// Corner of the 4 px white photo frame.
  static const double frameWidth = 4;

  // ---- free play setup (01) ------------------------------------------------------
  static const double playSide = 400;
  static const double playFlap = 250;
  static const double playFlapPhone = 50;
  static const double playStart = 78;
  static const double playStartPhone = 66;
  static const double playBarCount = 112;
  static const double playStripHeight = 206;
  static const double playStripFrameWidth = 226;
  static const double playStripFrameHeight = 152;
  static const double playStripGap = 10;
  static const double playStripLeft = -150;
  static const double playStripTop = 24;
  static const double playStripHolesTop = 20;

  /// Left card narrower than this: the options take more rows.
  static const double playNarrowCard = 800;
  static const double playSideNarrow = 320;
  static const double playLowBelowHeight = 740;
  static const double playTallFrom = 850;
  static const double playFlapMin = 88;

  /// Window height the summary needs besides its big number.
  static const double playSideRest = 562;

  // ---- daily (02, 03) ------------------------------------------------------------
  static const double dailyStripMin = 200;
  static const double dailyFramePhone = 120;
  static const double dailyLeafWidth = 104;
  static const double dailyLeafHeight = 168;
  static const double dailyLeafWidthPhone = 46;
  static const double dailyLeafHeightPhone = 70;
  static const double dailyStartWidth = 250;
  static const double dailyStartHeight = 84;
  static const double dailyStartHeightPhone = 72;
  static const double dailyCountdown = 50;
  static const double dailyCountdownPhone = 34;
  static const double dailyBar = 74;
  static const double dailyBarPhone = 64;
  static const double dailyTotal = 116;
  static const double dailyTotalPhone = 90;
  static const double dailyTotalWidth = 470;
  static const double dailyActionsWidth = 330;
  static const double dailyScoreBar = 10;
  static const double dailyRowMin = 62;

  static const double dailyFrameGap = 16;
  static const double dailyFrameGapPhone = 7;

  /// Two columns narrower than this: smaller total, buttons and gaps.
  static const double dailyNarrow = 1200;
  static const double dailyTotalWidthNarrow = 320;
  static const double dailyActionsWidthNarrow = 220;
  static const double dailyTileMin = 56;

  /// Phone windows lower than this: smaller parts, so the action stays in
  /// the first screen.
  static const double dailyLowBelowHeight = 760;
  static const double dailyFrameLow = 98;
  static const double dailyTileMinLow = 44;
  static const double dailyRowMinLow = 44;
  static const double dailyTotalLow = 54;
  static const double dailyStartHeightLow = 62;
  static const double dailyActionPhone = 62;
  static const double dailyActionLow = 50;
  static const double dailyLinkPhone = 58;

  // ---- game over (04) --------------------------------------------------------------
  static const double overSummary = 500;
  static const double overActions = 300;
  static const double overTotal = 139;
  static const double overTotalPhone = 94;
  static const double overSquare = 46;
  static const double overSquarePhone = 34;
  static const double overSquareLabel = 44;
  static const double overPhotoMin = 130;
  static const double overPhotoPhone = 170;
  static const double overBar = 9;
  static const double overCardMin = 210;
  static const double overPreview = 420;

  /// Two columns narrower than this: smaller total and buttons.
  static const double overNarrow = 1200;
  static const double overSummaryNarrow = 340;
  static const double overActionsNarrow = 200;
  static const double overTotalNarrow = 100;
  static const double overShare = 50;
  static const double overAgainPhone = 68;

  /// Phone layout from this width: photo and texts side by side.
  static const double overRowFrom = 600;
  static const double overRowPhoto = 320;

  // ---- profile (05) ----------------------------------------------------------------
  static const double profileIdentity = 430;
  static const double profileAvatar = 116;
  static const double profileAvatarPhone = 88;
  static const double profileFlap = 69;
  static const double profileFlapPhone = 47;
  static const double profileLeafMax = 60;
  static const double profileSettings = 330;
  static const double profileEraName = 120;
  static const double profileEraScore = 56;
  static const double profileBar = 16;
  static const double profileEraRow = 36;
  static const double profileRecentRow = 56;

  /// Three columns narrower than this: smaller numbers in two rows.
  static const double profileNarrow = 1200;
  static const double profileSettingsNarrow = 250;
  static const double profileAction = 52;
  static const double profileActionMax = 72;
  static const double profileTile = 46;
  static const double profileDialog = 620;
  static const int profileAvatarColumns = 6;
  static const int profileAvatarColumnsPhone = 4;
  static const int profileRecent = 5;

  // ---- sign in (06) ----------------------------------------------------------------
  static const double loginForm = 440;
  static const double loginField = 56;
  static const double loginButton = 60;
  static const double loginGuest = 52;
  static const double loginStripPhone = 150;
  static const double loginStripWide = 600;
  static const double loginStripShare = 0.3;
  static const double loginStripMinWindow = 500;
  static const double loginFilmSide = 48;
  static const double loginFormSide = 64;
}

/// Text styles of the A12.4b pages.
abstract final class AppPageText {
  /// Display face (Barlow Condensed 700) at [size].
  static TextStyle display(
    double size, {
    Color color = AppColors.textPrimary,
    double height = 1.05,
  }) => AppTextStyles.button.copyWith(
    fontSize: size,
    height: height,
    color: color,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  /// Body face at [size].
  static TextStyle body(
    double size, {
    Color color = AppColors.textPrimary,
    FontWeight weight = FontWeight.w500,
    double height = 1.35,
  }) => AppTextStyles.body.copyWith(
    fontSize: size,
    height: height,
    color: color,
    fontWeight: weight,
  );
}
