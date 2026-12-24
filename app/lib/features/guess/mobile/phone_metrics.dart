import 'dart:ui';

import '../../../core/theme/app_sizes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/flap_number.dart';

/// Size rules of the phone guess screen (A12.2), derived from the window
/// only. A short window (h < 780, e.g. 360 x 640 or 360 x 740) and a phone held sideways
/// get the compact rhythm and the smaller year leaves.
class PhoneGuessMetrics {
  const PhoneGuessMetrics._({
    required this.compact,
    required this.photoHeight,
    required this.yearFlaps,
    required this.tabsTop,
    required this.contentTop,
    required this.actionBottom,
    required this.groupGap,
  });

  factory PhoneGuessMetrics.of(Size window, {bool landscape = false}) {
    final compact =
        landscape || window.height < AppSizes.phoneCompactBelowHeight;
    final share = compact
        ? AppSizes.phonePhotoShareCompact
        : AppSizes.phonePhotoShare;
    // Never taller than 4:3 of the column (292 px on a 390 px phone).
    final top = window.width * 0.75;
    final low = AppSizes.mobilePhotoMinHeight;
    final photo = (window.height * share).clamp(low, top < low ? low : top);
    return PhoneGuessMetrics._(
      compact: compact,
      photoHeight: photo.toDouble(),
      yearFlaps: landscape
          ? FlapSize.phoneTiny
          : compact
          ? FlapSize.phoneCompact
          : FlapSize.phone,
      tabsTop: landscape
          ? AppSizes.phoneTabsTopLandscape
          : compact
          ? AppSizes.phoneTabsTopCompact
          : AppSizes.phoneTabsTop,
      contentTop: compact
          ? AppSizes.phoneContentTopCompact
          : AppSizes.phoneContentTop,
      actionBottom: landscape
          ? AppSizes.phoneActionTop
          : compact
          ? AppSizes.phoneActionBottomCompact
          : AppSizes.phoneActionBottom,
      groupGap: landscape
          ? AppSpacing.s6
          : compact
          ? AppSpacing.s8
          : AppSpacing.s12,
    );
  }

  final bool compact;

  /// Portrait only (sideways the photo fills the left column).
  final double photoHeight;
  final FlapSize yearFlaps;
  final double tabsTop;
  final double contentTop;
  final double actionBottom;

  /// Space between the year leaves, the slider and the step buttons.
  final double groupGap;
}
