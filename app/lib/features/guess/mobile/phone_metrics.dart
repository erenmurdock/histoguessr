import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../../core/theme/app_sizes.dart';
import '../../../core/theme/app_spacing.dart';

/// Size rules of the phone play screens (A12.4b), derived from the window
/// only. The controls keep their natural height and the photo takes ALL the
/// remaining height. A window lower than
/// [AppSizes.phoneCompactBelowHeight] gets the lower content area and year
/// leaves; a phone held sideways keeps two columns.
class PhoneGuessMetrics {
  const PhoneGuessMetrics._({
    required this.compact,
    required this.contentHeight,
    required this.yearFlap,
    required this.stepHeight,
    required this.gapAboveSlider,
    required this.gapBelowSlider,
  });

  factory PhoneGuessMetrics.of(Size window, {bool landscape = false}) {
    if (landscape) {
      return const PhoneGuessMetrics._(
        compact: true,
        contentHeight: 0,
        yearFlap: AppSizes.flapPhoneTinyHeight,
        stepHeight: AppSizes.buttonHeight44,
        gapAboveSlider: AppSpacing.s6,
        gapBelowSlider: AppSpacing.s6,
      );
    }
    final compact = window.height < AppSizes.phoneCompactBelowHeight;
    return PhoneGuessMetrics._(
      compact: compact,
      contentHeight: compact
          ? AppSizes.phoneContentCompact
          : AppSizes.phoneContent,
      yearFlap: compact
          ? AppSizes.phoneYearFlapCompact
          : AppSizes.phoneYearFlap,
      stepHeight: compact ? AppSizes.buttonHeight44 : AppSizes.buttonHeight48,
      // The thumb is as tall as the slider: this is the gap to the leaves.
      gapAboveSlider: compact ? AppSpacing.s6 : AppSpacing.s12,
      gapBelowSlider: compact ? AppSpacing.s6 : AppSpacing.s10,
    );
  }

  final bool compact;

  /// Height of the "When?" / "Where?" area (the same for both tabs, so the
  /// photo never changes size when the tab changes); 0 = the rest of the
  /// column (sideways).
  final double contentHeight;
  final double yearFlap;
  final double stepHeight;
  final double gapAboveSlider;
  final double gapBelowSlider;
}

/// Sizes of the phone round result (A12.4b).
abstract final class PhoneResultMetrics {
  /// The window without the device's own insets.
  static Size usable(BuildContext context) =>
      MediaQuery.paddingOf(context).deflateSize(MediaQuery.sizeOf(context));

  /// Height of the map card: [AppSizes.phoneResultMap], less only when the
  /// photo would get under [AppSizes.phoneResultPhotoMin].
  static double mapHeight(Size window) {
    final rest =
        window.height -
        AppSizes.phoneTopBarHeight -
        AppSizes.phoneResultPhotoMin -
        AppSizes.phoneResultFixed;
    return math.max(
      AppSizes.phoneResultMapMinLandscape,
      math.min(AppSizes.phoneResultMap, rest),
    );
  }

  /// Width of the cards on a phone held sideways.
  static double landscapeSide(Size window) => (window.width * 0.45)
      .clamp(280.0, AppSizes.mobileLandscapeSidebar)
      .toDouble();

  /// The map itself inside its card, for deciding which captions fit.
  static Size mapSize(Size window, {required bool landscape}) {
    const frame = 2 * (AppSizes.phoneMapCardPadding + AppSizes.borderWidth);
    if (landscape) {
      return Size(
        landscapeSide(window) - 2 * AppSpacing.s12 - frame,
        AppSizes.phoneResultMapMinLandscape - frame,
      );
    }
    final width = math.min(window.width, AppSizes.mobileContentMaxWidth);
    return Size(
      width - 2 * AppSizes.phoneResultInset - frame,
      mapHeight(window) - frame,
    );
  }
}
