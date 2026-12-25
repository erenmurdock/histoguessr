import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_page_theme.dart';
import '../theme/app_sizes.dart';
import '../theme/app_text_styles.dart';
import 'avatar_image.dart';
import 'interactive_surface.dart';

/// The account button of the header: the chosen avatar picture (A11.0a),
/// or the initials while none is known.
class AvatarButton extends StatelessWidget {
  const AvatarButton({
    super.key,
    required this.initials,
    required this.semanticLabel,
    required this.onTap,
    this.active = false,
    this.avatarId,
    this.onDark = false,
  });

  /// On the film top bar (A12.4b): light edge, yellow ring when [active].
  final bool onDark;

  final String initials;

  /// 1-12; null = show [initials].
  final int? avatarId;
  final String semanticLabel;
  final VoidCallback? onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return InteractiveSurface(
      semanticLabel: semanticLabel,
      onTap: onTap,
      selected: active,
      radius: AppSizes.minTouchTarget / 2,
      builder: (context, hovered) {
        return Container(
          width: AppSizes.minTouchTarget,
          height: AppSizes.minTouchTarget,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active && !onDark
                ? AppColors.accent
                : AppColors.surfaceRaised,
            border: Border.all(
              width: onDark
                  ? (active
                        ? AppPageSizes.avatarRing
                        : AppPageSizes.outlineWidth)
                  : AppSizes.borderWidth,
              color: onDark
                  ? (active
                        ? AppColors.accent
                        : hovered
                        ? AppColors.onDock
                        : AppColors.track)
                  : (active || hovered)
                  ? AppColors.accentText
                  : AppColors.borderStrong,
            ),
          ),
          padding: avatarId == null
              ? null
              : const EdgeInsets.all(AppSizes.focusRingGap),
          child: avatarId == null
              ? Text(
                  initials,
                  maxLines: 1,
                  style: AppTextStyles.button.copyWith(
                    fontSize: 18,
                    color: active && !onDark
                        ? AppColors.onAccent
                        : AppColors.accentText,
                  ),
                )
              : AvatarImage(
                  avatarId: avatarId,
                  size: AppSizes.minTouchTarget - 2 * AppSizes.focusRingGap,
                ),
        );
      },
    );
  }
}
