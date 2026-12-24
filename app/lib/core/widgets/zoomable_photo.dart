import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'app_icon_button.dart';
import 'photo_frame.dart';
import 'skeleton_box.dart';

/// Already-localized texts of [ZoomablePhoto].
class ZoomablePhotoLabels {
  const ZoomablePhotoLabels({
    required this.zoomIn,
    required this.zoomOut,
    required this.fullscreen,
    required this.closeFullscreen,
    required this.loading,
    required this.error,
  });

  final String zoomIn;
  final String zoomOut;
  final String fullscreen;
  final String closeFullscreen;
  final String loading;
  final String error;
}

/// Keeps a zoom transform inside the frame: the pan part is limited so the
/// photo never leaves a gap at an edge (scene [0..w]x[0..h] must cover the
/// viewport), and at scale 1 the result is exactly the identity (centred).
/// Every scale change goes through this (buttons, wheel, pinch).
Matrix4 clampZoomTransform(Matrix4 m, Size size) {
  final s = m.getMaxScaleOnAxis();
  if (s <= 1.0001 || size.isEmpty) return Matrix4.identity();
  final scale = s.clamp(ZoomablePhoto.minScale, ZoomablePhoto.maxScale);
  final t = m.getTranslation();
  final tx = t.x.clamp(size.width * (1 - scale), 0.0);
  final ty = t.y.clamp(size.height * (1 - scale), 0.0);
  return Matrix4.identity()
    ..translateByDouble(tx, ty, 0, 1)
    ..scaleByDouble(scale, scale, 1, 1);
}

/// Zooms [m] by [factor] around the viewport point [focal], then clamps.
Matrix4 zoomAround(Matrix4 m, double factor, Offset focal, Size size) {
  final current = m.getMaxScaleOnAxis();
  final target = (current * factor).clamp(
    ZoomablePhoto.minScale,
    ZoomablePhoto.maxScale,
  );
  final applied = target / current;
  final z = Matrix4.identity()
    ..translateByDouble(focal.dx, focal.dy, 0, 1)
    ..scaleByDouble(applied, applied, 1, 1)
    ..translateByDouble(-focal.dx, -focal.dy, 0, 1);
  return clampZoomTransform(z * m, size);
}

/// [PhotoFrame] with pinch/drag zoom, +/− buttons and a full-screen view.
/// Shows a [SkeletonBox] while the image loads and a text on error.
class ZoomablePhoto extends StatefulWidget {
  const ZoomablePhoto({
    super.key,
    required this.image,
    required this.labels,
    this.semanticLabel,
    this.topLeft,
    this.caption,
    this.controlsAtLeft = false,
    this.controlsAtTop = false,
    this.mobile = false,
    this.topRight,
  });

  static const double _step = 1.5;
  static const double minScale = 1;
  static const double maxScale = 6;

  final ImageProvider image;
  final ZoomablePhotoLabels labels;
  final String? semanticLabel;

  /// Overlay at the top left (e.g. an [ImageKindBadge]).
  final Widget? topLeft;

  /// Text on a dark fade at the bottom (e.g. the round result's answer).
  final Widget? caption;

  /// true = the zoom / full-screen buttons sit at the bottom left, stacked
  /// (the enlarged map panel covers the bottom right).
  final bool controlsAtLeft;

  /// true = the buttons sit at the top right instead (the round result: the
  /// answer caption owns the bottom). Wins over [controlsAtLeft].
  final bool controlsAtTop;

  /// Mobile layout (A9.1a): edge to edge, fills the height it is given, only
  /// a 44x44 full-screen button at the bottom right (pinch zooms in the frame
  /// and in the full-screen view); [caption] keeps the mobile result's
  /// 36 / 16 / 12 padding.
  final bool mobile;

  /// Mobile only (A12.2): a widget in the top right corner (the "How to
  /// play?" button). The full-screen button is then a white 48 px button in
  /// the bottom right.
  final Widget? topRight;

  @override
  State<ZoomablePhoto> createState() => _ZoomablePhotoState();
}

class _ZoomablePhotoState extends State<ZoomablePhoto> {
  final TransformationController _transform = TransformationController();
  final GlobalKey _viewerKey = GlobalKey();

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  /// Buttons zoom around the centre of the visible area.
  void _zoomBy(double factor) {
    final box = _viewerKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    _transform.value = zoomAround(
      _transform.value,
      factor,
      box.size.center(Offset.zero),
      box.size,
    );
  }

  /// After a pinch / drag / wheel: keep the pan inside the frame, snap to the
  /// identity at scale 1.
  void _settle() {
    final box = _viewerKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final fixed = clampZoomTransform(_transform.value, box.size);
    if (fixed != _transform.value) _transform.value = fixed;
  }

  void _openFullscreen() {
    showDialog<void>(
      context: context,
      barrierColor: AppColors.film,
      builder: (context) => _FullscreenPhoto(
        image: widget.image,
        labels: widget.labels,
        semanticLabel: widget.semanticLabel,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.labels;
    final buttons = [
      AppIconButton(
        icon: LucideIcons.zoomIn,
        semanticLabel: l.zoomIn,
        onPressed: () => _zoomBy(ZoomablePhoto._step),
      ),
      AppIconButton(
        icon: LucideIcons.zoomOut,
        semanticLabel: l.zoomOut,
        onPressed: () => _zoomBy(1 / ZoomablePhoto._step),
      ),
      AppIconButton(
        icon: LucideIcons.maximize,
        semanticLabel: l.fullscreen,
        onPressed: _openFullscreen,
      ),
    ];
    const gap = SizedBox(width: AppSpacing.s8, height: AppSpacing.s8);
    Widget controls(Axis axis) => Flex(
      direction: axis,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < buttons.length; i++) ...[
          if (i > 0) gap,
          buttons[i],
        ],
      ],
    );
    if (widget.mobile && widget.topRight != null) {
      return PhotoFrame(
        bleed: true,
        expand: true,
        slotInset: AppSpacing.s14,
        topLeft: widget.topLeft,
        topRight: widget.topRight,
        bottomRight: AppIconButton(
          key: const ValueKey('photo-fullscreen'),
          icon: LucideIcons.maximize,
          semanticLabel: l.fullscreen,
          onPressed: _openFullscreen,
          variant: AppIconButtonVariant.surface,
          size: AppIconButtonSize.large48,
        ),
        child: InteractiveViewer(
          key: _viewerKey,
          transformationController: _transform,
          onInteractionEnd: (_) => _settle(),
          minScale: ZoomablePhoto.minScale,
          maxScale: ZoomablePhoto.maxScale,
          child: PhotoImage(
            image: widget.image,
            labels: l,
            semanticLabel: widget.semanticLabel,
            fit: BoxFit.cover,
          ),
        ),
      );
    }
    if (widget.mobile) {
      return PhotoFrame(
        bleed: true,
        expand: true,
        slotInset: AppSpacing.s10,
        captionPadding: const EdgeInsets.fromLTRB(
          AppSpacing.s16,
          AppSizes.mobilePhotoCaptionTop,
          AppSpacing.s16,
          AppSpacing.s12,
        ),
        topLeft: widget.topLeft,
        caption: widget.caption,
        // With a caption the full-screen button moves to the top right (the
        // caption owns the bottom).
        topRight: widget.caption == null ? null : buttons[2],
        bottomRight: widget.caption == null ? buttons[2] : null,
        child: InteractiveViewer(
          key: _viewerKey,
          transformationController: _transform,
          onInteractionEnd: (_) => _settle(),
          minScale: ZoomablePhoto.minScale,
          maxScale: ZoomablePhoto.maxScale,
          child: PhotoImage(
            image: widget.image,
            labels: l,
            semanticLabel: widget.semanticLabel,
            fit: BoxFit.cover,
          ),
        ),
      );
    }
    return PhotoFrame(
      topLeft: widget.topLeft,
      caption: widget.caption,
      topRight: widget.controlsAtTop ? controls(Axis.horizontal) : null,
      bottomRight: widget.controlsAtTop || widget.controlsAtLeft
          ? null
          : controls(Axis.horizontal),
      bottomLeft: widget.controlsAtLeft && !widget.controlsAtTop
          ? controls(Axis.vertical)
          : null,
      child: InteractiveViewer(
        key: _viewerKey,
        transformationController: _transform,
        onInteractionEnd: (_) => _settle(),
        minScale: ZoomablePhoto.minScale,
        maxScale: ZoomablePhoto.maxScale,
        child: PhotoImage(
          image: widget.image,
          labels: l,
          semanticLabel: widget.semanticLabel,
          fit: BoxFit.cover,
        ),
      ),
    );
  }
}

/// The photo with its loading skeleton and error text (shared by
/// [ZoomablePhoto] and the guess screen's photo stage, A12.2).
class PhotoImage extends StatelessWidget {
  const PhotoImage({
    super.key,
    required this.image,
    required this.labels,
    required this.fit,
    this.semanticLabel,
    this.alignment = Alignment.center,
  });

  final ImageProvider image;
  final ZoomablePhotoLabels labels;
  final BoxFit fit;
  final String? semanticLabel;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    return Image(
      image: image,
      fit: fit,
      alignment: alignment,
      width: double.infinity,
      height: double.infinity,
      semanticLabel: semanticLabel,
      frameBuilder: (context, child, frame, sync) {
        if (sync || frame != null) return child;
        return SkeletonBox(semanticLabel: labels.loading);
      },
      errorBuilder: (context, error, stack) => Container(
        color: AppColors.surfaceRaised,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(AppSpacing.s20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              LucideIcons.imageOff,
              size: 32,
              color: AppColors.textMuted,
            ),
            const SizedBox(height: AppSpacing.s8),
            Text(
              labels.error,
              textAlign: TextAlign.center,
              style: AppTextStyles.caption.copyWith(color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _FullscreenPhoto extends StatefulWidget {
  const _FullscreenPhoto({
    required this.image,
    required this.labels,
    this.semanticLabel,
  });

  final ImageProvider image;
  final ZoomablePhotoLabels labels;
  final String? semanticLabel;

  @override
  State<_FullscreenPhoto> createState() => _FullscreenPhotoState();
}

class _FullscreenPhotoState extends State<_FullscreenPhoto> {
  final TransformationController _transform = TransformationController();
  final GlobalKey _viewerKey = GlobalKey();

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  void _settle() {
    final box = _viewerKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final fixed = clampZoomTransform(_transform.value, box.size);
    if (fixed != _transform.value) _transform.value = fixed;
  }

  @override
  Widget build(BuildContext context) {
    final image = widget.image;
    final labels = widget.labels;
    final semanticLabel = widget.semanticLabel;
    return Dialog.fullscreen(
      backgroundColor: AppColors.film,
      child: Stack(
        fit: StackFit.expand,
        children: [
          InteractiveViewer(
            key: _viewerKey,
            transformationController: _transform,
            onInteractionEnd: (_) => _settle(),
            minScale: ZoomablePhoto.minScale,
            maxScale: ZoomablePhoto.maxScale,
            child: PhotoImage(
              image: image,
              labels: labels,
              semanticLabel: semanticLabel,
              fit: BoxFit.contain,
            ),
          ),
          Positioned(
            top: AppSpacing.s16 + MediaQuery.paddingOf(context).top,
            right: AppSpacing.s16 + MediaQuery.paddingOf(context).right,
            child: AppIconButton(
              icon: LucideIcons.x,
              semanticLabel: labels.closeFullscreen,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
        ],
      ),
    );
  }
}
