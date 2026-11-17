enum ScreenSize { compact, medium, expanded }

abstract final class AppSizes {
  static const double minTouchTarget = 44;

  static const double borderWidth = 1;
  static const double focusRingWidth = 2;
  static const double focusRingGap = 2;

  static const double icon14 = 14;
  static const double icon16 = 16;
  static const double icon18 = 18;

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

  /// Enlarged map panel (A5.3c): fractions of the photo area (width and
  /// height), the level used first, the gap to the photo corner, the size
  /// change animation and the shadow.
  static const List<double> guessMapPanelFractions = [0.5, 0.65, 0.85];
  static const int guessMapPanelDefaultLevel = 1;
  static const double guessMapPanelInset = 12;
  static const Duration guessMapPanelAnimation = Duration(milliseconds: 200);
  static const double guessMapPanelShadowBlur = 24;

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
}
