import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import 'interactive_surface.dart';

/// [surface]: white fill without an edge, for the white boxes over the
/// guess photo (A12.2).
enum AppIconButtonVariant { overlay, outline, surface }

/// [large48]: photo controls on the guess screen (A12.2).
enum AppIconButtonSize { small36, medium44, large48 }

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

  double get _side => switch (size) {
    AppIconButtonSize.small36 => 36,
    AppIconButtonSize.medium44 => AppSizes.minTouchTarget,
    AppIconButtonSize.large48 => AppSizes.photoControlHeight,
  };
  double get _radius =>
      size == AppIconButtonSize.small36 ? AppRadius.button : AppRadius.button;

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
          final plain = variant == AppIconButtonVariant.surface;
          final borderColor = overlay
              ? (hovered ? AppColors.accentText : AppColors.borderStrong)
              : (hovered ? AppColors.borderStrong : AppColors.border);
          return Container(
            width: _side,
            height: _side,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: plain
                  ? (hovered ? AppColors.surfaceRaised : AppColors.surface)
                  : overlay
                  ? AppColors.surface
                  : null,
              borderRadius: BorderRadius.circular(
                plain ? AppRadius.input : _radius,
              ),
              border: plain
                  ? null
                  : Border.all(width: AppSizes.borderWidth, color: borderColor),
            ),
            child: Icon(
              icon,
              size: switch (size) {
                AppIconButtonSize.small36 => AppSizes.icon16,
                AppIconButtonSize.medium44 => AppSizes.icon18,
                AppIconButtonSize.large48 => AppSizes.photoControlIcon,
              },
              color: AppColors.textPrimary,
            ),
          );
        },
      ),
    );
  }
}
