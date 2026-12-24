import 'package:flutter/painting.dart';

import '../../../core/theme/app_sizes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/flap_number.dart';

/// Sizes of the desktop guess screen (A12.2), from the window alone.
class DesktopGuessMetrics {
  const DesktopGuessMetrics._(this.window);

  factory DesktopGuessMetrics.of(Size window) => DesktopGuessMetrics._(window);

  final Size window;

  /// Short window: 132 px dock and the compact flaps.
  bool get short => window.height < AppSizes.dockCompactBelowHeight;

  /// Narrow window: compact flaps, icon-only hint button, smaller gaps.
  bool get narrow => window.width < AppSizes.dockNarrowBelowWidth;

  /// Very narrow: narrower step buttons.
  bool get tight => window.width < AppSizes.dockTightBelowWidth;

  double get dockHeight =>
      short ? AppSizes.dockHeightCompact : AppSizes.dockHeight;

  FlapSize get yearFlaps => short || narrow ? FlapSize.compact : FlapSize.large;

  bool get hintIconOnly => narrow;

  double get dockGap => narrow ? AppSpacing.s24 : AppSpacing.s36;

  double get submitWidth =>
      narrow ? AppSizes.dockSubmitWidthCompact : AppSizes.dockSubmitWidth;

  double get stepMinWidth =>
      tight ? AppSizes.dockStepMinWidthTight : AppSizes.dockStepMinWidth;

  /// Photo area above the dock (without an inline error strip).
  Size get photoArea => Size(window.width, window.height - dockHeight);

  /// Top of the free photo area under the overlay boxes.
  static const double overlayBottom =
      AppSizes.overlayInsetY + AppSizes.overlayBoxHeight + AppSpacing.s12;

  /// Room the corner map card may take in a photo area of [area]: under the
  /// top boxes, [AppSizes.overlayInsetY] above the dock and inside the side
  /// insets.
  static Size cornerMapLimit(Size area) => Size(
    area.width - 2 * AppSizes.overlayInsetX,
    area.height - overlayBottom - AppSizes.overlayInsetY,
  );
}
