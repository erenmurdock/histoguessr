import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_page_theme.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import 'interactive_surface.dart';

/// An underlined text link with a 44 px touch target (A12.4b pages).
/// [onDark]: white, for navy and film grounds.
class TextLink extends StatelessWidget {
  const TextLink({
    super.key,
    required this.label,
    required this.onTap,
    this.semanticLabel,
    this.onDark = false,
    this.fontSize = 15,
    this.strong = false,
  });

  final String label;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final bool onDark;
  final double fontSize;

  /// Navy and bold, for the one link of a card.
  final bool strong;

  @override
  Widget build(BuildContext context) => InteractiveSurface(
    semanticLabel: semanticLabel ?? label,
    onTap: onTap,
    role: SurfaceRole.link,
    radius: AppRadius.small,
    focusRingInset: const EdgeInsets.symmetric(vertical: AppSpacing.s8),
    builder: (context, hovered) {
      final color = onDark
          ? (hovered ? AppColors.accent : AppColors.onDock)
          : (hovered != strong
                ? AppColors.accentText
                : AppColors.textSecondary);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.s10),
        child: Text(
          label,
          style:
              AppPageText.body(
                fontSize,
                weight: strong ? FontWeight.w700 : FontWeight.w600,
                color: color,
              ).copyWith(
                decoration: TextDecoration.underline,
                decorationColor: color,
              ),
        ),
      );
    },
  );
}
