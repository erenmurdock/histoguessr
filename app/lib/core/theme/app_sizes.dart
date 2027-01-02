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
  static const double mobileContentMaxWidth = 900;
  static const double mobileSidePadding = 16;
  static const double mobileTouchTarget = 44;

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

  /// Smallest height of the "Where?" card's map box (A5.4 fix): the box is
  /// never squashed below this.
  static const double whereMapMinHeight = 200;

  /// Card map height on very short windows (A5.4 density tiny); the enlarge
  /// panel gives the real working area.
  static const double whereMapTinyHeight = 160;

  /// Login screen (A7.1a): card width, text field height, backdrop blur.
  static const double loginCardMaxWidth = 440;
  static const double textFieldHeight = 50;

  /// Story of a closed round (A11.2): width of the "Read more" dialog.
  static const double storyDialogMaxWidth = 560;

  /// Round result screen (A5.4).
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

  // ---- guess screen (A12.2) -------------------------------------------------

  /// Desktop guess screen (A12.2, `ekranlar/06_masaustu_yeni_duzen.png`):
  /// window margin, gap between the photo column and the side column, side
  /// column width = window x [desktopSideShare] within min / max.
  static const double desktopMargin = 18;
  static const double desktopColumnGap = 16;
  static const double desktopSideShare = 0.27;
  static const double desktopSideMin = 330;
  static const double desktopSideMax = 430;

  /// Side column rhythm by height tier (normal / reduced / tiny): gap between
  /// cards, navy card padding, white card padding, status card height,
  /// action row height.
  static const double desktopCardGap = 12;
  static const double desktopCardGapReduced = 8;
  static const double desktopCardGapTiny = 6;
  static const double desktopDarkPadding = 20;
  static const double desktopDarkPaddingReduced = 14;
  static const double desktopDarkPaddingTiny = 10;
  static const double desktopLightPadding = 16;
  static const double desktopLightPaddingReduced = 12;
  static const double desktopLightPaddingTiny = 8;
  static const double desktopStatusHeight = 64;
  static const double desktopStatusHeightReduced = 56;
  static const double desktopStatusHeightTiny = 48;

  /// Line of the "Puan" caption when it stands above the score board.
  static const double statusCaptionHeight = 18;
  static const double desktopActionHeight = 80;
  static const double desktopActionHeightReduced = 64;
  static const double desktopActionHeightSmall = 56;
  static const double desktopActionHeightTiny = 52;

  /// Year (guess) and round score (result) flap caps by tier, and the
  /// tallest leaf for its width (h / w).
  static const double desktopYearFlapMax = 120;
  static const double desktopYearFlapReduced = 84;
  static const double desktopYearFlapSmall = 60;
  static const double desktopYearFlapTiny = 44;

  /// Desktop result: the map keeps at least this height; below it the
  /// timeline goes first.
  static const double desktopResultMapMin = 140;
  static const double desktopScoreFlapMax = 96;
  static const double desktopScoreFlapReduced = 72;
  static const double desktopScoreFlapSmall = 56;
  static const double desktopScoreFlapTiny = 44;
  static const double flapPanelMaxAspect = 1.45;

  /// Round score board on the desktop result: a leaf is at most this many
  /// times as wide as it is tall (a lone "0" does not stretch).
  static const double flapPanelLeafMaxWidth = 0.8;

  /// Header row of a side card, the place line under it, the "Ne zaman?"
  /// era column and its gap to the flaps.
  static const double desktopCardTitleRow = 30;
  static const double desktopPlaceLine = 20;
  static const double desktopEraWidth = 40;

  /// Smallest map in the side column; the hint button next to "Tahmin et".
  static const double desktopHintWidth = 140;
  static const double desktopHintWidthIcon = 64;

  /// Side column narrower than this: the hint button shows its icon only.
  static const double desktopHintIconBelow = 380;

  /// Result: score bars, timeline height, answer card width on the photo.
  static const double resultBarHeight = 10;
  static const double resultTimelineHeight = 54;
  static const double answerCardMaxWidth = 460;

  /// Result map: room kept at the bottom for the two-line attribution when
  /// the camera fits the pins and their captions.
  static const double mapAttributionReserve = 34;

  /// Spinner of the map's loading cover (A12.3).
  static const double mapLoadingSpinner = 24;
  static const double mapLoadingSpinnerStroke = 2.5;

  static const double phoneResultPhotoMin = 140;
  static const double phoneResultFlap = 48;
  static const double phoneResultCardPadding = 14;

  static const double phoneResultMapMinLandscape = 110;

  static const double phoneResultLeafAspect = 0.64;

  /// Window height below which the film holes go (their room goes to the
  /// photo).
  static const double filmPerforationsMinHeight = 600;

  /// Film holes: size, gap between holes, margin above and below a row.
  static const double filmHoleWidth = 16;
  static const double filmHoleHeight = 12;

  /// Film perforation pitch: from the start of one hole to the start of
  /// the next (hole 16 + space 18).
  static const double filmHolePitch = 34;
  static const double filmRowInset = 18;

  /// White frame of the photo and the inset of what sits on it (logo, kind,
  /// help, photo buttons, hints panel, answer card).
  static const double photoFrameBorder = 4;
  static const double photoOverlayInset = 20;

  /// Blur of the photo copy behind a contained (portrait) photo.
  static const double photoBackdropBlur = 28;

  /// Enlarged map: share of the photo area (width and height).
  static const double mapEnlargedShare = 0.65;

  /// Navy bottom bar of the desktop guess screen and its short-window height.
  static const double dockHeightCompact = 132;

  /// White boxes over the photo (logo, rounds, score, help).
  static const double overlayBoxHeight = 52;

  /// Round boxes (desktop / phone).
  static const double roundBoxWidth = 42;
  static const double roundBoxHeight = 32;
  static const double roundBoxPhoneWidth = 25;
  static const double roundBoxPhoneHeight = 28;

  /// Flip board leaves: large (dock year), compact (short or narrow window),
  /// phone (equal columns), small (score and time over the photo) and phone
  /// small (phone top row). Widths of the separator slots ('.' and ':').
  static const double flapPanelHeight = 120;
  static const double flapPhoneHeight = 114;
  static const double flapPhoneCompactHeight = 84;
  static const double flapPhoneTinyHeight = 52;
  static const double flapSmallWidth = 26;
  static const double flapSmallHeight = 36;
  static const double flapSmallSeparatorWidth = 12;
  static const double flapPhoneSmallWidth = 18;
  static const double flapPhoneSmallHeight = 28;
  static const double flapPhoneSmallSeparatorWidth = 8;
  static const double flapLargeSeparatorWidth = 37;
  static const double flapLargeGap = 7;
  static const double flapSmallGap = 2;

  /// [FlapSize.board] (A12.4b): shares of the leaf height.
  static const double flapBoardSeparatorShare = 0.27;
  static const double flapBoardGapShare = 0.06;

  /// Narrowest leaf of a board, as a share of its height.
  static const double flapBoardLeafAspect = 0.56;
  static const double flapSplitPhone = 3;
  static const double flapSplitSmall = 2;

  /// Leaf turn: rotateX(-88deg) to 0 (durations: AppMotion).
  static const double flapStartAngleDegrees = -88;
  static const double flapPerspective = 1 / 700;

  /// Dock controls.
  static const double dockActionHeight = 72;
  static const double dockIcon = 22;

  /// Clock on the desktop "Süre doldu" card.
  static const double timedOutIcon = 32;

  /// Year slider on the dock.
  static const double dockSliderTrack = 10;
  static const double dockSliderThumbWidth = 24;
  static const double dockSliderThumbWidthPhone = 28;
  static const double dockSliderThumbHeight = 44;
  static const double dockSliderThumbBorder = 4;
  static const double dockSliderTickMajor = 12;
  static const double dockSliderTickMinor = 6;
  static const double dockSliderTickWidth = 1;
  static const double dockSliderLabelRow = 18;

  /// Photo controls (bottom left) and the hints panel.
  static const double photoControlHeight = 48;
  static const double photoControlIcon = 20;
  static const double hintsPanelMaxWidth = 340;

  /// Photo fit: below this visible share of a cover fit the photo starts in
  /// contain.
  static const double photoCoverMinVisibleShare = 0.45;

  /// Focus point of a cover fit (x, y as alignment -1..1): 50 % / 62 %.
  static const double photoCoverFocusY = 0.24;

  /// Phone guess screen.
  static const double phoneTopBarHeight = 52;
  static const double phoneCompactBelowHeight = 760;
  static const double phoneHintWidth = 58;
  static const double phoneActionHeight = 56;
  static const double phoneTabHeight = 40;
  static const double phoneTabPadding = 4;
  static const double phoneTopBarPaddingX = 14;
  static const double phoneSideInset = 16;
  static const double phoneEraWidth = 30;
  static const double phoneMapCardPadding = 6;
  static const double phoneHintBadge = 20;

  /// Vertical rhythm of the phone body: normal / short window (h < 720).
  static const double phoneTabsTop = 10;
  static const double phoneTabsTopLandscape = 8;
  static const double phoneActionBottom = 18;
  static const double phoneActionTop = 12;

  // ---- phone play screens (A12.4b) ---------------------------------------------

  /// Height of the "When?" / "Where?" area under the tabs.
  static const double phoneContent = 226;
  static const double phoneContentCompact = 184;
  static const double phoneYearFlap = 92;
  static const double phoneYearFlapCompact = 66;

  /// Text of the phone action buttons.
  static const double phoneActionText = 29;
  static const double phoneAsideText = 23;
  static const double phoneAsideWidth = 104;

  /// Side inset of the round result and of its answer card.
  static const double phoneResultInset = 14;

  /// Height of the result map card.
  static const double phoneResultMap = 212;

  /// Everything under the photo of the result except the map card: score
  /// card, gaps, action row (with some slack for a penalty line).
  static const double phoneResultFixed = 186;

  /// Room the attribution leaves at its right end when it sits at the map's
  /// top edge beside the +/− column.
  static const double mapAttributionTopInset = 60;

  /// Widest one-line map attribution (its box) and its height on one line,
  /// for keeping pins off it.
  static const double mapAttributionWidth = 290;
  static const double mapAttributionLine = 22;

  /// Eyebrow and source line of the phone's answer card.
  static const double answerSmallText = 13;
  static const double hairGap = 2;
}
