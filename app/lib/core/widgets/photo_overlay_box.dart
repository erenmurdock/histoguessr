import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';

/// White box over the guess photo (A12.2): logo, round boxes, score, time,
/// help. 52 px high, no shadow.
class PhotoOverlayBox extends StatelessWidget {
  const PhotoOverlayBox({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: AppSpacing.s20),
    this.height = AppSizes.overlayBoxHeight,
  });

  final Widget child;
  final EdgeInsets padding;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      // As wide as its content.
      child: Center(widthFactor: 1, child: child),
    );
  }
}
