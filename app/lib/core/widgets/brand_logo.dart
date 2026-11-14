import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import 'interactive_surface.dart';

class BrandLogo extends StatelessWidget {
  const BrandLogo({
    super.key,
    this.size = 28,
    this.onTap,
    this.semanticLabel = _brand,
  });

  static const String _brand = 'HistoGuessr';

  final double size;
  final VoidCallback? onTap;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.title1.copyWith(
      fontSize: size,
      letterSpacing: -0.5,
    );
    final text = Text.rich(
      TextSpan(
        style: style,
        children: const [
          TextSpan(
            text: 'Histo',
            style: TextStyle(color: AppColors.textPrimary),
          ),
          TextSpan(
            text: 'Guessr',
            style: TextStyle(color: AppColors.accent),
          ),
        ],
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
