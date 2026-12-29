import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_opacity.dart';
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

/// The fit a round starts with (A12.2): a portrait photo is contained; a
/// landscape one covers the frame unless cover would show less than
/// [AppSizes.photoCoverMinVisibleShare] of it.
BoxFit initialPhotoFit(Size? image, Size box) {
  if (image == null) return BoxFit.cover;
  if (image.height > image.width) return BoxFit.contain;
  return coverVisibleShare(image, box) < AppSizes.photoCoverMinVisibleShare
      ? BoxFit.contain
      : BoxFit.cover;
}

/// Size of a photo of [image] proportions covering [box] (the box itself
/// when the proportions are unknown).
Size coverSize(Size? image, Size box) {
  if (image == null || image.isEmpty || box.isEmpty) return box;
  final scale = math.max(box.width / image.width, box.height / image.height);
  return Size(image.width * scale, image.height * scale);
}

/// Keeps a pan/zoom [m] of [content] inside [viewport]: scale within
/// [ZoomablePhoto.minScale] (1) .. [ZoomablePhoto.maxScale]; a side larger
/// than the viewport never shows an edge, a smaller side stays centred.
Matrix4 clampContentTransform(Matrix4 m, Size viewport, Size content) {
  if (viewport.isEmpty || content.isEmpty) return Matrix4.identity();
  final scale = m.getMaxScaleOnAxis().clamp(
    ZoomablePhoto.minScale,
    ZoomablePhoto.maxScale,
  );
  final t = m.getTranslation();
  double axis(double value, double view, double size) {
    final scaled = size * scale;
    if (scaled <= view) return (view - scaled) / 2;
    return value.clamp(view - scaled, 0.0);
  }

  return Matrix4.identity()
    ..translateByDouble(
      axis(t.x, viewport.width, content.width),
      axis(t.y, viewport.height, content.height),
      0,
      1,
    )
    ..scaleByDouble(scale, scale, 1, 1);
}

/// The opening view of a covering photo: centred across, at the focus
/// height ([AppSizes.photoCoverFocusY]) along the cropped direction.
Matrix4 initialContentTransform(Size viewport, Size content) {
  final fy = (AppSizes.photoCoverFocusY + 1) / 2;
  return clampContentTransform(
    Matrix4.identity()..translateByDouble(
      (viewport.width - content.width) / 2,
      (viewport.height - content.height) * fy,
      0,
      1,
    ),
    viewport,
    content,
  );
}

/// Where the photo buttons sit on the stage.
enum PhotoControlsPlacement {
  /// One row at the bottom left (guessing).
  bottomLeft,

  /// One row at the top right (round result: the answer card is at the
  /// bottom left).
  topRight,

  /// A column at the bottom left with an icon-only fit button (guessing,
  /// while the enlarged map covers the right side of the photo).
  bottomLeftColumn,

  /// One row at the bottom right (rooms, A13.6).
  bottomRight,
}

/// The photo of the desktop guess screen (A12.2), drawn inside its frame:
/// a covering photo opens at the focus point and can be dragged to see the
/// cropped parts (never past its edges); a contained photo (portrait, or
/// a cover that would show too little) sits on a blurred, darkened copy of
/// itself, so the frame never shows a flat empty area. Wheel / pinch zoom
/// and the zoom buttons stay inside the frame. A new [key] per round resets
/// the zoom and the fit.
class PhotoStage extends StatefulWidget {
  const PhotoStage({
    super.key,
    required this.image,
    required this.labels,
    this.imageSize,
    this.semanticLabel,
    this.controlsInset = AppSizes.photoOverlayInset,
    this.placement = PhotoControlsPlacement.bottomLeft,
    this.showControls = true,
    this.alwaysCover = false,
  });

  /// Phone (A12.4b): every photo covers, whatever its proportions.
  final bool alwaysCover;

  final ImageProvider image;
  final PhotoStageLabels labels;

  /// The photo's pixel size (from the round), for the opening fit.
  final Size? imageSize;
  final String? semanticLabel;
  final double controlsInset;
  final PhotoControlsPlacement placement;
  final bool showControls;

  /// Height of the control row (for the layout of what sits above it).
  static const double controlsHeight = AppSizes.photoControlHeight;

  @override
  State<PhotoStage> createState() => _PhotoStageState();
}

class _PhotoStageState extends State<PhotoStage> {
  final TransformationController _transform = TransformationController();

  /// null = the opening fit (by the visible share); set by the button.
  BoxFit? _chosenFit;

  /// Viewport, content and fit the current transform was made for.
  Object? _transformFor;
  Size _viewport = Size.zero;
  Size _content = Size.zero;

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  void _zoomBy(double factor) {
    if (_viewport.isEmpty) return;
    final m = _transform.value;
    final current = m.getMaxScaleOnAxis();
    final target = (current * factor).clamp(
      ZoomablePhoto.minScale,
      ZoomablePhoto.maxScale,
    );
    final applied = target / current;
    final focal = _viewport.center(Offset.zero);
    final z = Matrix4.identity()
      ..translateByDouble(focal.dx, focal.dy, 0, 1)
      ..scaleByDouble(applied, applied, 1, 1)
      ..translateByDouble(-focal.dx, -focal.dy, 0, 1);
    _transform.value = clampContentTransform(z * m, _viewport, _content);
  }

  void _settle() {
    final fixed = clampContentTransform(_transform.value, _viewport, _content);
    if (fixed != _transform.value) _transform.value = fixed;
  }

  void _toggleFit(BoxFit current) {
    setState(() {
      _chosenFit = current == BoxFit.cover ? BoxFit.contain : BoxFit.cover;
      _transformFor = null;
    });
  }

  Widget _controls(BoxFit fit) {
    final l = widget.labels;
    final column = widget.placement == PhotoControlsPlacement.bottomLeftColumn;
    final fitLabel = fit == BoxFit.cover ? l.fitAll : l.fill;
    final fitIcon = fit == BoxFit.cover
        ? LucideIcons.minimize2
        : LucideIcons.maximize2;
    final buttons = <Widget>[
      AppIconButton(
        icon: LucideIcons.zoomIn,
        semanticLabel: l.photo.zoomIn,
        variant: AppIconButtonVariant.surface,
        size: AppIconButtonSize.large48,
        onPressed: () => _zoomBy(1.5),
      ),
      AppIconButton(
        icon: LucideIcons.zoomOut,
        semanticLabel: l.photo.zoomOut,
        variant: AppIconButtonVariant.surface,
        size: AppIconButtonSize.large48,
        onPressed: () => _zoomBy(1 / 1.5),
      ),
      if (column)
        AppIconButton(
          key: const ValueKey('photo-fit-toggle'),
          icon: fitIcon,
          semanticLabel: fitLabel,
          variant: AppIconButtonVariant.surface,
          size: AppIconButtonSize.large48,
          onPressed: () => _toggleFit(fit),
        )
      else
        AppButton(
          key: const ValueKey('photo-fit-toggle'),
          label: fitLabel,
          variant: AppButtonVariant.surface,
          size: AppButtonSize.medium,
          leadingIcon: fitIcon,
          onPressed: () => _toggleFit(fit),
        ),
    ];
    final spaced = <Widget>[
      for (var i = 0; i < buttons.length; i++) ...[
        if (i > 0) const SizedBox(width: AppSpacing.s8, height: AppSpacing.s8),
        buttons[i],
      ],
    ];
    return column
        ? Column(
            key: const ValueKey('photo-controls'),
            mainAxisSize: MainAxisSize.min,
            children: spaced,
          )
        : Row(
            key: const ValueKey('photo-controls'),
            mainAxisSize: MainAxisSize.min,
            children: spaced,
          );
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.labels;
    final inset = widget.controlsInset;
    return LayoutBuilder(
      builder: (context, box) {
        final viewport = box.biggest;
        final fit = widget.alwaysCover
            ? BoxFit.cover
            : _chosenFit ?? initialPhotoFit(widget.imageSize, viewport);
        final content = fit == BoxFit.cover
            ? coverSize(widget.imageSize, viewport)
            : viewport;
        final key = (viewport, content, fit);
        _viewport = viewport;
        _content = content;
        if (_transformFor != key) {
          _transformFor = key;
          // Set before the viewer below is built (it is a descendant of this
          // builder, so marking it dirty here is allowed).
          _transform.value = initialContentTransform(viewport, content);
        }
        final image = PhotoImage(
          key: ValueKey('photo-stage-image-${fit.name}'),
          image: widget.image,
          labels: l.photo,
          semanticLabel: widget.semanticLabel,
          fit: fit,
        );
        return ColoredBox(
          color: AppColors.film,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (fit == BoxFit.contain) _backdrop(),
              ClipRect(
                child: InteractiveViewer(
                  transformationController: _transform,
                  onInteractionEnd: (_) => _settle(),
                  minScale: ZoomablePhoto.minScale,
                  maxScale: ZoomablePhoto.maxScale,
                  constrained: false,
                  child: SizedBox(
                    width: content.width,
                    height: content.height,
                    child: image,
                  ),
                ),
              ),
              if (widget.showControls)
                switch (widget.placement) {
                  PhotoControlsPlacement.topRight => Positioned(
                    right: inset,
                    top: inset,
                    child: _controls(fit),
                  ),
                  PhotoControlsPlacement.bottomRight => Positioned(
                    right: inset,
                    bottom: inset,
                    child: _controls(fit),
                  ),
                  _ => Positioned(
                    left: inset,
                    bottom: inset,
                    child: _controls(fit),
                  ),
                },
            ],
          ),
        );
      },
    );
  }

  /// The same photo (same provider: no extra request), blurred and darkened,
  /// behind a contained photo.
  Widget _backdrop() {
    return ExcludeSemantics(
      key: const ValueKey('photo-stage-backdrop'),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ImageFiltered(
            imageFilter: ui.ImageFilter.blur(
              sigmaX: AppSizes.photoBackdropBlur,
              sigmaY: AppSizes.photoBackdropBlur,
              tileMode: TileMode.clamp,
            ),
            child: Image(
              image: widget.image,
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
              errorBuilder: (context, error, stack) => const SizedBox.shrink(),
            ),
          ),
          ColoredBox(
            color: AppColors.film.withValues(
              alpha: AppOpacity.photoBackdropScrim,
            ),
          ),
        ],
      ),
    );
  }
}
