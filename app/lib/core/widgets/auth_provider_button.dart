import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'interactive_surface.dart';

/// Full-width light button for "Continue with Google" (A7.1a): text-colour
/// fill, dark label, strong border, 52 px high, radius 12. null [onPressed]
/// = disabled.
class AuthProviderButton extends StatelessWidget {
  const AuthProviderButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return InteractiveSurface(
      semanticLabel: label,
      onTap: onPressed,
      radius: AppRadius.r12,
      builder: (context, hovered) {
        return Container(
          height: AppSizes.buttonHeight52,
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s20),
          decoration: BoxDecoration(
            color: hovered ? AppColors.textSecondary : AppColors.textPrimary,
            borderRadius: BorderRadius.circular(AppRadius.r12),
            border: Border.all(
              width: AppSizes.borderWidth,
              color: AppColors.borderStrong,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: AppSizes.icon18, color: AppColors.onAccent),
              const SizedBox(width: AppSpacing.s10),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.button.copyWith(
                    fontSize: 15,
                    color: AppColors.onAccent,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
