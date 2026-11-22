import 'package:flutter/widgets.dart';

import '../theme/app_sizes.dart';

/// Which guess-screen layout a window gets (A9.1a).
enum GuessFormFactor {
  /// >= 900 px wide and >= 500 px high: the desktop layout (unchanged).
  desktop,

  /// < 900 px wide, upright: the phone / small tablet layout.
  mobilePortrait,

  /// Window lower than 500 px (any width): a phone held sideways.
  mobileLandscape;

  bool get isMobile => this != GuessFormFactor.desktop;

  /// The rule depends on the window's size only, never on the device type.
  static GuessFormFactor forSize(Size size) {
    if (size.height < AppSizes.mobileLandscapeMaxHeight) {
      return GuessFormFactor.mobileLandscape;
    }
    if (size.width < AppSizes.guessStackBreakpoint) {
      return GuessFormFactor.mobilePortrait;
    }
    return GuessFormFactor.desktop;
  }

  static GuessFormFactor of(BuildContext context) =>
      forSize(MediaQuery.sizeOf(context));
}
