enum ScreenSize { compact, medium, expanded }

abstract final class AppSizes {
  static const double minTouchTarget = 44;

  static const double borderWidth = 1;
  static const double focusRingWidth = 2;
  static const double focusRingGap = 2;

  /// Underline under the active [NavLink] (A12.1); drawn inside the
  /// link's bottom padding so it takes no space.
  static const double navActiveUnderline = 3;
  static const double navActiveUnderlineGap = 4;

  static const double icon14 = 14;
  static const double icon16 = 16;
  static const double icon18 = 18;

  /// Smallest button (dense layouts, A5.4); below the 44 px touch target, only
  /// used on short desktop windows.
  static const double buttonHeight40 = 40;
  static const double buttonHeight44 = 44;
  static const double buttonHeight48 = 48;
  static const double buttonHeight52 = 52;
  static const double buttonHeight56 = 56;

  /// Height of the year slider control (A5.1).
  static const double yearSliderHeight = 28;

  /// Height of the tick-label row under the year slider (A5.1).
  static const double scaleLabelRowHeight = 16;

  /// Guess screen (A5.3b): side column width and the width below which the
  /// two columns stack.
  static const double guessSidebarWidth = 380;
  static const double guessStackBreakpoint = 900;

  /// Mobile guess / result layout (A9.1a). Width below
  /// [guessStackBreakpoint] = portrait phone / small tablet; a window lower
  /// than [mobileLandscapeMaxHeight] (any width) = phone held sideways.
  static const double mobileLandscapeMaxHeight = 500;
  static const double mobileHeaderHeight = 56;
  static const double mobileContentMaxWidth = 560;
  static const double mobileSidePadding = 16;
  static const double mobileTabMinHeight = 52;
  static const double mobileTouchTarget = 44;
  static const double mobileSubmitHeight = 54;
  static const double mobilePhotoMaxHeight = 250;
  static const double mobilePhotoMinHeight = 150;

  /// Share of the window height the photo may take (390x844 -> ~250 px).
  static const double mobilePhotoHeightShare = 0.296;
  static const double mobileResultPhotoHeight = 190;
  static const double mobileResultPhotoShare = 0.225;
  static const double mobileResultMapMinHeight = 150;

  /// Top padding of the answer caption on the mobile result photo.
  static const double mobilePhotoCaptionTop = 36;

  /// Sideways phone: width of the right column (tabs, content, buttons).
  static const double mobileLandscapeSidebar = 360;

  /// Profile page (A7.3): left column width and avatar size.
  static const double profileSidebarWidth = 340;
  static const double profileAvatar = 64;
  static const double profileTwoColumnBreakpoint = 900;

  /// Nickname + avatar (A11.0a): avatar grid item (wide / narrow), the
  /// full-body preview, the selected ring and the check badge.
  static const double avatarPickerItem = 64;
  static const double avatarPickerItemCompact = 56;
  static const double avatarPreview = 168;
  static const double avatarSelectedRing = 3;
  static const double avatarCheckBadge = 20;
  static const double avatarCheckIcon = 13;

  /// Setup card width (one card, centred).
  static const double profileSetupCardWidth = 560;

  /// Enlarged map panel (A5.3c): fractions of the photo area (width and
  /// height), the level used first, the gap to the photo corner, the size
  /// change animation and the shadow.
  static const List<double> guessMapPanelFractions = [0.5, 0.65, 0.85];
  static const int guessMapPanelDefaultLevel = 1;
  static const double guessMapPanelInset = 12;
  static const Duration guessMapPanelAnimation = Duration(milliseconds: 200);

  /// Smallest height of the "Where?" card's map box (A5.4 fix): the box is
  /// never squashed below this; a map narrower than
  /// [mapCompactAttributionWidth] shows the short attribution.
  static const double whereMapMinHeight = 200;

  /// Card map height on very short windows (A5.4 density tiny); the enlarge
  /// panel gives the real working area.
  static const double whereMapTinyHeight = 160;
  static const double mapCompactAttributionWidth = 320;

  /// Login screen (A7.1a): card width, text field height, backdrop blur.
  static const double loginCardMaxWidth = 440;
  static const double textFieldHeight = 50;

  /// Story of a closed round (A11.2): width of the "Read more" dialog.
  static const double storyDialogMaxWidth = 560;

  /// Narrowest photo the round result accepts for the story card under it
  /// (A11.2): when the card would push the photo below this width, the story
  /// opens from the "Story" button in the answer caption instead.
  static const double storyCardMinPhotoWidth = 560;

  /// Round result screen (A5.4).
  static const double resultMapAspectRatio = 11 / 6;
  static const double resultBarHeight = 8;
  static const double timelineHeight = 54;
  static const double timelineMarker = 12;
  static const double timelineLineThickness = 2;
  static const double resultLineWidth = 2.5;
  static const double resultLineHaloWidth = 5;
  static const double resultLineDash = 4;
  static const double resultLineGap = 3;

  /// Admin panel (A8.1b): side menu width, the width below which the menu
  /// becomes a strip on top, menu item height and icon size.
  static const double adminSidebarWidth = 260;
  static const double adminSidebarBreakpoint = 900;

  /// Below this width or height the admin frame draws nothing (a transient
  /// near-zero window, e.g. while DevTools opens, must not overflow).
  static const double adminMinFrameSide = 200;
  static const double adminNavItemHeight = 44;
  static const double adminNavIcon = 18;
  static const double adminNavBadge = 22;
  static const double adminThumbWidth = 72;
  static const double adminThumbHeight = 48;
  static const double adminTableSkeletonHeight = 220;

  /// Image pool page (A8.2b): counters, search box, filters, table.
  static const double adminStatProgressHeight = 6;
  static const double adminSearchHeight = 44;
  static const double adminSearchMinWidth = 240;
  static const double adminSearchMaxWidth = 360;
  static const double adminSearchIcon = 16;
  static const double adminFilterDividerHeight = 28;
  static const double adminFilterDividerMinWidth = 760;
  static const double adminStatPairBreakpoint = 640;
  static const double adminTableMinWidth = 860;
  static const double adminBadgeHeight = 26;

  /// Admin image form (A8.3c): input height and the base widths of the
  /// image column (left) and the form column (right).
  static const double adminFieldHeight = 44;
  static const double adminFormLeftColumn = 420;
  static const double adminFormRightColumn = 560;

  /// Admin location editor (A8.3c-2a): map ratio 11:6, side by side from this
  /// inner width, ring outline 1 px, slider track height.
  static const double adminLocationMapAspect = 11 / 6;
  static const double adminLocationSideBySide = 560;
  static const double adminRingLineWidth = 1;
  static const double adminSliderTrackHeight = 4;

  /// MFA enrolment QR code (A8.1b): at least 200 px, always black on white
  /// with a quiet zone of [qrQuietZoneModules] white modules.
  static const double adminMfaCardMaxWidth = 640;
  static const double adminMfaStackBreakpoint = 520;
  static const double qrSize = 200;
  static const double qrPadding = 12;
  static const int qrQuietZoneModules = 4;

  static const double maxContentWidth = 1440;
  static const double pagePaddingDesktop = 32;
  static const double pagePaddingMobile = 16;

  /// compact < 600, medium < 1024, expanded >= 1024.
  static const double breakpointCompact = 600;
  static const double breakpointMedium = 1024;

  static ScreenSize screenSizeForWidth(double width) {
    if (width < breakpointCompact) return ScreenSize.compact;
    if (width < breakpointMedium) return ScreenSize.medium;
    return ScreenSize.expanded;
  }

  // ---- first-game tour (A11.0b) -------------------------------------------

  /// Widest the tour card gets.
  static const double tourCardMaxWidth = 360;

  /// Space between the highlighted widget and the spotlight's edge.
  static const double tourSpotlightPadding = 8;

  /// Diameter of the "How to play?" button's attention dot.
  static const double tourHelpDot = 10;
}
