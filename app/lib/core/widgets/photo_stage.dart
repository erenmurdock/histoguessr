import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import 'app_button.dart';
import 'app_icon_button.dart';
import 'zoomable_photo.dart';

/// Already-localized texts of [PhotoStage].
class PhotoStageLabels {
  const PhotoStageLabels({
    required this.photo,
    required this.fitAll,
    required this.fill,
  });

  final ZoomablePhotoLabels photo;

  /// "Tamamını gör" (cover -> contain).
  final String fitAll;

  /// "Ekranı kapla" (contain -> cover).
  final String fill;
}

/// Share of the photo that a cover fit leaves visible in a box.
double coverVisibleShare(Size image, Size box) {
  if (image.isEmpty || box.isEmpty) return 1;
  final r = image.width / image.height;
  final R = box.width / box.height;
  return r < R ? r / R : R / r;
}

/// The fit a round starts with (A12.2): cover, unless cover would show less
/// than [AppSizes.photoCoverMinVisibleShare] of the photo.
BoxFit initialPhotoFit(Size? image, Size box) {
  if (image == null) return BoxFit.cover;
  return coverVisibleShare(image, box) < AppSizes.photoCoverMinVisibleShare
      ? BoxFit.contain
      : BoxFit.cover;
}

/// Full-bleed photo of the desktop guess screen (A12.2): film ground, cover
/// (focus 50 % / 62 %) or contain, wheel / pinch / drag zoom kept inside the
/// frame. The zoom-in, zoom-out and "fit all / fill" buttons sit in ONE
/// horizontal row at [controlsPadding] from the bottom left. A new [key]
/// per round resets the zoom and the fit.
class PhotoStage extends StatefulWidget {
  const PhotoStage({
    super.key,
    required this.image,
    required this.labels,
    this.imageSize,
    this.semanticLabel,
    this.controlsPadding = const EdgeInsets.only(
      left: AppSizes.overlayInsetX,
      bottom: AppSizes.overlayInsetX,
    ),
    this.showControls = true,
  });

  final ImageProvider image;
  final PhotoStageLabels labels;

  /// The photo's pixel size (from the round), for the opening fit.
  final Size? imageSize;
  final String? semanticLabel;
  final EdgeInsets controlsPadding;
  final bool showControls;

  /// Height of the control row (for the layout of what sits above it).
  static const double controlsHeight = AppSizes.photoControlHeight;

  @override
  State<PhotoStage> createState() => _PhotoStageState();
}

class _PhotoStageState extends State<PhotoStage> {
  final TransformationController _transform = TransformationController();
  final GlobalKey _viewerKey = GlobalKey();

  /// null = the opening fit (by the visible share); set by the button.
  BoxFit? _chosenFit;

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  Size? get _viewport =>
      (_viewerKey.currentContext?.findRenderObject() as RenderBox?)?.size;

  void _zoomBy(double factor) {
    final size = _viewport;
    if (size == null) return;
    _transform.value = zoomAround(
      _transform.value,
      factor,
      size.center(Offset.zero),
      size,
    );
  }

  void _settle() {
    final size = _viewport;
    if (size == null) return;
    final fixed = clampZoomTransform(_transform.value, size);
    if (fixed != _transform.value) _transform.value = fixed;
  }

  void _toggleFit(BoxFit current) {
    setState(() {
      _chosenFit = current == BoxFit.cover ? BoxFit.contain : BoxFit.cover;
      _transform.value = Matrix4.identity();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.labels;
    return LayoutBuilder(
      builder: (context, box) {
        final fit =
            _chosenFit ?? initialPhotoFit(widget.imageSize, box.biggest);
        return ColoredBox(
          color: AppColors.film,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ClipRect(
                child: InteractiveViewer(
                  key: _viewerKey,
                  transformationController: _transform,
                  onInteractionEnd: (_) => _settle(),
                  minScale: ZoomablePhoto.minScale,
                  maxScale: ZoomablePhoto.maxScale,
                  child: PhotoImage(
                    key: ValueKey('photo-stage-image-${fit.name}'),
                    image: widget.image,
                    labels: l.photo,
                    semanticLabel: widget.semanticLabel,
                    fit: fit,
                    alignment: fit == BoxFit.cover
                        ? const Alignment(0, AppSizes.photoCoverFocusY)
                        : Alignment.center,
                  ),
                ),
              ),
              if (widget.showControls)
                Positioned(
                  left: widget.controlsPadding.left,
                  bottom: widget.controlsPadding.bottom,
                  child: Row(
                    key: const ValueKey('photo-controls'),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppIconButton(
                        icon: LucideIcons.zoomIn,
                        semanticLabel: l.photo.zoomIn,
                        variant: AppIconButtonVariant.surface,
                        size: AppIconButtonSize.large48,
                        onPressed: () => _zoomBy(1.5),
                      ),
                      const SizedBox(width: AppSpacing.s8),
                      AppIconButton(
                        icon: LucideIcons.zoomOut,
                        semanticLabel: l.photo.zoomOut,
                        variant: AppIconButtonVariant.surface,
                        size: AppIconButtonSize.large48,
                        onPressed: () => _zoomBy(1 / 1.5),
                      ),
                      const SizedBox(width: AppSpacing.s8),
                      AppButton(
                        key: const ValueKey('photo-fit-toggle'),
                        label: fit == BoxFit.cover ? l.fitAll : l.fill,
                        variant: AppButtonVariant.surface,
                        size: AppButtonSize.medium,
                        leadingIcon: fit == BoxFit.cover
                            ? LucideIcons.minimize2
                            : LucideIcons.maximize2,
                        onPressed: () => _toggleFit(fit),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
