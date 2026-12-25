import 'package:flutter/material.dart';

import '../profile/avatars.dart';
import '../theme/app_colors.dart';

/// A round avatar picture (A11.0a). The 256 or 512 px variant is picked from
/// the painted size; an unknown number shows the default avatar. Decorative
/// by default (the caller labels the surrounding control).
class AvatarImage extends StatelessWidget {
  const AvatarImage({
    super.key,
    required this.avatarId,
    required this.size,
    this.semanticLabel,
    this.ground = AppColors.surfaceRaised,
  });

  final int? avatarId;
  final double size;

  /// Behind the figure.
  final Color ground;

  /// When set the picture is announced as an image with this label.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1;
    final variant = size * dpr <= 256
        ? AvatarVariant.chest256
        : AvatarVariant.chest512;
    final image = ClipOval(
      child: SizedBox.square(
        dimension: size,
        child: ColoredBox(
          color: ground,
          child: Image.asset(
            avatarAsset(avatarId, variant),
            width: size,
            height: size,
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
            excludeFromSemantics: true,
            errorBuilder: (context, error, stack) => const SizedBox.shrink(),
          ),
        ),
      ),
    );
    final label = semanticLabel;
    if (label == null) return ExcludeSemantics(child: image);
    return Semantics(
      label: label,
      image: true,
      excludeSemantics: true,
      child: image,
    );
  }
}

/// The full-body picture of an avatar (choice preview; not cropped round).
class AvatarFullImage extends StatelessWidget {
  const AvatarFullImage({
    super.key,
    required this.avatarId,
    required this.size,
  });

  final int? avatarId;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Image.asset(
        avatarAsset(avatarId, AvatarVariant.full512),
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
        excludeFromSemantics: true,
        errorBuilder: (context, error, stack) =>
            SizedBox.square(dimension: size),
      ),
    );
  }
}
