import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_opacity.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import 'interactive_surface.dart';

enum AppIconButtonVariant { overlay, outline }

enum AppIconButtonSize { small36, medium44 }

/// Square icon button. The 36 size draws 36x36 but keeps a 44x44 hit area.
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
    this.variant = AppIconButtonVariant.overlay,
    this.size = AppIconButtonSize.medium44,
    this.focusNode,
  });

  final IconData icon;

  /// Used both as semantics label and tooltip.
  final String semanticLabel;
  final VoidCallback? onPressed;
  final AppIconButtonVariant variant;
  final AppIconButtonSize size;

  /// Optional external focus node.
  final FocusNode? focusNode;

  double get _side => size == AppIconButtonSize.small36 ? 36 : 44;
  double get _radius =>
      size == AppIconButtonSize.small36 ? AppRadius.r8 : AppRadius.r10;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: semanticLabel,
      excludeFromSemantics: true,
      child: InteractiveSurface(
        semanticLabel: semanticLabel,
        focusNode: focusNode,
        onTap: onPressed,
        radius: _radius,
        builder: (context, hovered) {
          final overlay = variant == AppIconButtonVariant.overlay;
          final borderColor = overlay
              ? (hovered ? AppColors.accent : AppColors.borderStrong)
              : (hovered ? AppColors.borderStrong : AppColors.border);
          return Container(
            width: _side,
            height: _side,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: overlay
                  ? AppColors.background.withValues(alpha: AppOpacity.overlay)
                  : null,
              borderRadius: BorderRadius.circular(_radius),
              border: Border.all(
                width: AppSizes.borderWidth,
                color: borderColor,
              ),
            ),
            child: Icon(
              icon,
              size: size == AppIconButtonSize.small36
                  ? AppSizes.icon16
                  : AppSizes.icon18,
              color: AppColors.textPrimary,
            ),
          );
        },
      ),
    );
  }
}
