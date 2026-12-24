import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';

enum AppCardVariant { standard, highlight, inset }

class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.variant = AppCardVariant.standard,
    this.radius,
    this.padding,
  });

  final Widget child;
  final AppCardVariant variant;

  /// Overrides the variant's default corner radius.
  final double? radius;

  /// Overrides the variant's default padding.
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final inset = variant == AppCardVariant.inset;
    final (bg, border) = switch (variant) {
      AppCardVariant.standard => (AppColors.surface, AppColors.border),
      AppCardVariant.highlight => (
        AppColors.surfaceRaised,
        AppColors.borderStrong,
      ),
      AppCardVariant.inset => (AppColors.background, AppColors.border),
    };
    return Container(
      padding:
          padding ?? EdgeInsets.all(inset ? AppSpacing.s12 : AppSpacing.s20),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(
          radius ?? (inset ? AppRadius.card : AppRadius.card),
        ),
        border: Border.all(width: AppSizes.borderWidth, color: border),
      ),
      child: child,
    );
  }
}
