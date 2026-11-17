import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_opacity.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';

/// Rounded, clipped frame for a historical image (or any [child]).
class PhotoFrame extends StatelessWidget {
  const PhotoFrame({
    super.key,
    this.aspectRatio = 3 / 2,
    this.image,
    this.child,
    this.fit = BoxFit.cover,
    this.semanticLabel,
    this.topLeft,
    this.topRight,
    this.bottomRight,
    this.bottomLeft,
    this.caption,
  }) : assert(
         image == null || child == null,
         'Provide either image or child, not both.',
       );

  static const double _slotInset = 14;
  static const double _errorIconSize = 32;
  static const double _captionBottomPadding = 18;

  final double aspectRatio;

  /// While loading the frame shows its surfaceRaised background; on error it
  /// shows a centered image-off icon.
  final ImageProvider? image;
  final Widget? child;
  final BoxFit fit;
  final String? semanticLabel;
  final Widget? topLeft;
  final Widget? topRight;
  final Widget? bottomRight;
  final Widget? bottomLeft;
  final Widget? caption;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: aspectRatio,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: AppColors.surfaceRaised,
          borderRadius: BorderRadius.circular(AppRadius.r14),
          border: Border.all(
            width: AppSizes.borderWidth,
            color: AppColors.border,
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (image != null)
              Image(
                image: image!,
                fit: fit,
                semanticLabel: semanticLabel,
                errorBuilder: (context, error, stack) => const Center(
                  child: Icon(
                    LucideIcons.imageOff,
                    size: _errorIconSize,
                    color: AppColors.textMuted,
                  ),
                ),
              )
            else
              ?child,
            if (topLeft != null)
              Positioned(left: _slotInset, top: _slotInset, child: topLeft!),
            if (topRight != null)
              Positioned(right: _slotInset, top: _slotInset, child: topRight!),
            if (bottomRight != null)
              Positioned(
                right: _slotInset,
                bottom: _slotInset,
                child: bottomRight!,
              ),
            if (bottomLeft != null)
              Positioned(
                left: _slotInset,
                bottom: _slotInset,
                child: bottomLeft!,
              ),
            if (caption != null)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.s20,
                    AppSpacing.s48,
                    AppSpacing.s20,
                    _captionBottomPadding,
                  ),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [
                        AppColors.background.withValues(
                          alpha: AppOpacity.captionFade,
                        ),
                        AppColors.background.withValues(alpha: 0),
                      ],
                    ),
                  ),
                  child: caption,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
