import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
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
  });

  static const double _step = 1.5;
  static const double _minScale = 1;
  static const double _maxScale = 6;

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

  void _zoomBy(double factor) {
    final box = _viewerKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final current = _transform.value.getMaxScaleOnAxis();
    final target = (current * factor).clamp(
      ZoomablePhoto._minScale,
      ZoomablePhoto._maxScale,
    );
    final applied = target / current;
    final center = box.size.center(Offset.zero);
    _transform.value = _transform.value.clone()
      ..translateByDouble(center.dx, center.dy, 0, 1)
      ..scaleByDouble(applied, applied, 1, 1)
      ..translateByDouble(-center.dx, -center.dy, 0, 1);
  }

  void _openFullscreen() {
    showDialog<void>(
      context: context,
      barrierColor: AppColors.background,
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
        minScale: ZoomablePhoto._minScale,
        maxScale: ZoomablePhoto._maxScale,
        child: _PhotoImage(
          image: widget.image,
          labels: l,
          semanticLabel: widget.semanticLabel,
          fit: BoxFit.cover,
        ),
      ),
    );
  }
}

class _PhotoImage extends StatelessWidget {
  const _PhotoImage({
    required this.image,
    required this.labels,
    required this.fit,
    this.semanticLabel,
  });

  final ImageProvider image;
  final ZoomablePhotoLabels labels;
  final BoxFit fit;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Image(
      image: image,
      fit: fit,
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

class _FullscreenPhoto extends StatelessWidget {
  const _FullscreenPhoto({
    required this.image,
    required this.labels,
    this.semanticLabel,
  });

  final ImageProvider image;
  final ZoomablePhotoLabels labels;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Dialog.fullscreen(
      backgroundColor: AppColors.background,
      child: Stack(
        fit: StackFit.expand,
        children: [
          InteractiveViewer(
            minScale: ZoomablePhoto._minScale,
            maxScale: ZoomablePhoto._maxScale,
            child: _PhotoImage(
              image: image,
              labels: labels,
              semanticLabel: semanticLabel,
              fit: BoxFit.contain,
            ),
          ),
          Positioned(
            top: AppSpacing.s16,
            right: AppSpacing.s16,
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
