import 'dart:ui';

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_opacity.dart';
import '../../core/theme/app_sizes.dart';

/// Decorative login background (A7.1a): blurred sepia blobs under a 78 %
/// dark layer. No real photo.
class LoginBackdrop extends StatelessWidget {
  const LoginBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: AppColors.mapLand),
          ImageFiltered(
            imageFilter: ImageFilter.blur(
              sigmaX: AppSizes.loginBackdropBlur,
              sigmaY: AppSizes.loginBackdropBlur,
              tileMode: TileMode.decal,
            ),
            child: const DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(-0.6, -0.5),
                  radius: 1.1,
                  colors: [
                    AppColors.accent,
                    AppColors.mapLand,
                    AppColors.mapSea,
                  ],
                  stops: [0, 0.55, 1],
                ),
              ),
            ),
          ),
          ColoredBox(
            color: AppColors.background.withValues(
              alpha: AppOpacity.loginOverlay,
            ),
          ),
        ],
      ),
    );
  }
}
