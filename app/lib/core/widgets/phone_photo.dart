import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_spacing.dart';
import 'app_icon_button.dart';
import 'photo_stage.dart';
import 'zoomable_photo.dart';

/// The photo of the phone play screens (A12.4b, design 07): it always covers
/// the space it gets, a finger drags the cropped parts into view (never past
/// an edge), two fingers zoom, and the white button opens the whole photo
/// full screen. A new [key] per round resets the view.
class PhonePhoto extends StatelessWidget {
  const PhonePhoto({
    super.key,
    required this.image,
    required this.labels,
    this.imageSize,
    this.semanticLabel,
    this.topLeft,
    this.topRight,
    this.fullscreenAtTop = false,
  });

  final ImageProvider image;
  final PhotoStageLabels labels;
  final Size? imageSize;
  final String? semanticLabel;

  /// Image kind badge.
  final Widget? topLeft;

  /// "How to play?" button (guessing).
  final Widget? topRight;

  /// Round result: the answer card owns the bottom, the full-screen button
  /// goes to the top right.
  final bool fullscreenAtTop;

  @override
  Widget build(BuildContext context) {
    const inset = AppSpacing.s12;
    final fullscreen = AppIconButton(
      key: const ValueKey('photo-fullscreen'),
      icon: LucideIcons.maximize,
      semanticLabel: labels.photo.fullscreen,
      variant: AppIconButtonVariant.surface,
      onPressed: () => showFullscreenPhoto(
        context,
        image: image,
        labels: labels.photo,
        semanticLabel: semanticLabel,
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        PhotoStage(
          image: image,
          labels: labels,
          imageSize: imageSize,
          semanticLabel: semanticLabel,
          alwaysCover: true,
          showControls: false,
        ),
        if (topLeft != null)
          Positioned(left: inset, top: inset, child: topLeft!),
        if (topRight != null)
          Positioned(right: inset, top: inset, child: topRight!),
        Positioned(
          right: inset,
          top: fullscreenAtTop ? inset : null,
          bottom: fullscreenAtTop ? null : inset,
          child: fullscreen,
        ),
      ],
    );
  }
}
