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
