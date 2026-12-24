import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import 'interactive_surface.dart';

/// The PastPin word mark (A12.1): one colour, display face 700.
class BrandLogo extends StatelessWidget {
  const BrandLogo({
    super.key,
    this.size = 28,
    this.onTap,
    this.semanticLabel = brandName,
    this.color = AppColors.textPrimary,
  });

  /// Product name shown to players.
  static const String brandName = 'PastPin';

  final double size;
  final VoidCallback? onTap;
  final String semanticLabel;

  /// Text colour: [AppColors.onDock] on a navy ground.
  final Color color;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      brandName,
      style: AppTextStyles.title1.copyWith(
        fontSize: size,
        letterSpacing: -0.5,
        color: color,
      ),
      maxLines: 1,
    );
    if (onTap == null) {
      return Semantics(
        label: semanticLabel,
        excludeSemantics: true,
        child: text,
      );
    }
    return InteractiveSurface(
      semanticLabel: semanticLabel,
      onTap: onTap,
      builder: (_, _) => text,
    );
  }
}
