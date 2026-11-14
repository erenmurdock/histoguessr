import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'interactive_surface.dart';

class NavLink extends StatelessWidget {
  const NavLink({
    super.key,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  static const double _horizontalPadding = 14;

  final String label;
  final VoidCallback? onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return InteractiveSurface(
      semanticLabel: label,
      onTap: onTap,
      role: SurfaceRole.link,
      selected: active,
      radius: 0,
      builder: (context, hovered) {
        final color = hovered
            ? AppColors.accentLight
            : (active ? AppColors.accent : AppColors.textPrimary);
        return Padding(
          padding: const EdgeInsets.symmetric(
            vertical: AppSpacing.s12,
            horizontal: _horizontalPadding,
          ),
          child: Text(
            label,
            maxLines: 1,
            style: AppTextStyles.body.copyWith(
              fontWeight: active ? FontWeight.w600 : FontWeight.w500,
              color: color,
            ),
          ),
        );
      },
    );
  }
}
