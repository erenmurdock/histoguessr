import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Static placeholder block shown while content loads (no animation, so it
/// never keeps tests or the frame scheduler busy).
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({super.key, this.semanticLabel});

  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticLabel,
      container: semanticLabel != null,
      child: const ColoredBox(
        color: AppColors.surfaceRaised,
        child: SizedBox.expand(),
      ),
    );
  }
}
