import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../map/geo_point.dart';
import '../map/guess_map.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'app_button.dart';
import 'app_icon_button.dart';
import 'input_modality.dart';
import 'interactive_surface.dart';

/// Texts of the map's loading cover (A12.3).
class WhereMapLoadLabels {
  const WhereMapLoadLabels({
    required this.loading,
    required this.failed,
    required this.retry,
  });

  /// "Harita yükleniyor".
  final String loading;

  /// "Harita yüklenemedi".
  final String failed;

  /// "Tekrar dene".
  final String retry;
}

/// The map of the "Where?" card (map, +/- buttons, keyboard handling, focus
/// ring, Semantics). Fills the space it is given, so the parent decides the
/// size: [WhereCard] puts it in an AspectRatio, the enlarged panel fills its
/// frame. Give it a GlobalKey to move it between the two without rebuilding
/// the platform view.
class WhereMapBox extends StatefulWidget {
  const WhereMapBox({
    super.key,
    required this.config,
    required this.mapBuilder,
    required this.controller,
    required this.semanticLabel,
    required this.semanticValue,
    required this.semanticHint,
    required this.zoomInLabel,
    required this.zoomOutLabel,
    required this.interactive,
    required this.onDropAtCenter,
    required this.loadLabels,
    this.showZoomButtons = true,
    this.expandButton,
    this.focusRingInside = false,
    this.borderRadius = AppRadius.card,
    this.zoomButtonSize = AppIconButtonSize.small36,
  });

  final GuessMapConfig config;
  final GuessMapBuilder mapBuilder;
  final GuessMapController controller;
  final String semanticLabel;
  final String semanticValue;
  final String semanticHint;
  final String zoomInLabel;
  final String zoomOutLabel;

  /// false in result mode: no drop-at-centre by keyboard or Semantics.
  final bool interactive;

  /// Enter / Space / Semantics tap: drop the pin at the map centre.
  final ValueChanged<GeoPoint> onDropAtCenter;

  /// Loading cover texts (A12.3).
  final WhereMapLoadLabels loadLabels;

  /// false: no +/- column (A12.3: the small desktop result map; wheel and
  /// keyboard still zoom).
  final bool showZoomButtons;

  /// How long a map may take to report itself ready before it is built
  /// again once by itself; after a second wait the "could not be loaded"
  /// view with "Try again" shows (A12.3).
  static const Duration loadTimeout = Duration(seconds: 8);

  /// Separate button at the top left corner ("enlarge map"); null = none.
  final Widget? expandButton;

  /// Draw the focus ring inside the box (when the parent clips).
  final bool focusRingInside;
  final double borderRadius;

  /// Size of the +/- buttons (the mobile map uses the 44 px ones, A9.1a).
  final AppIconButtonSize zoomButtonSize;

  @override
  State<WhereMapBox> createState() => _WhereMapBoxState();
}

class _WhereMapBoxState extends State<WhereMapBox> {
  static const double _panStep = 80;

  late final FocusNode _focus = FocusNode(onKeyEvent: _onKey);
  bool _showRing = false;

  // Map loading (A12.3): the map instance is keyed by [_attempt]; a new key
  // builds a new map (platform view). One automatic rebuild after
  // [WhereMapBox.loadTimeout], then the failed view with "Try again".
  int _attempt = 0;
  bool _autoRetried = false;
  bool _failed = false;
  Timer? _loadTimer;

  GuessMapController get _controller => widget.controller;

  bool get _ready => _controller.ready.value;

  @override
  void initState() {
    super.initState();
    InputModality.attach();
    _focus.addListener(_updateRing);
    InputModality.keyboardActive.addListener(_updateRing);
    _controller.ready.addListener(_onReadyChanged);
    _armLoadTimer();
  }

  @override
  void didUpdateWidget(WhereMapBox old) {
    super.didUpdateWidget(old);
    if (!identical(old.controller, widget.controller)) {
      old.controller.ready.removeListener(_onReadyChanged);
      widget.controller.ready.addListener(_onReadyChanged);
      _onReadyChanged();
    }
  }

  @override
  void dispose() {
    _loadTimer?.cancel();
    _controller.ready.removeListener(_onReadyChanged);
    _focus.removeListener(_updateRing);
    _focus.dispose();
    InputModality.keyboardActive.removeListener(_updateRing);
    InputModality.detach();
    super.dispose();
  }

  /// The map's readiness changed; it may say so in the middle of a build
  /// (a new map instance attaching), then the rebuild waits for the frame.
  void _onReadyChanged() {
    void apply() {
      if (!mounted) return;
      setState(() {
        if (_ready) {
          _loadTimer?.cancel();
          _failed = false;
          _autoRetried = false;
        }
      });
      if (!_ready && !_failed) _armLoadTimer();
    }

    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => apply());
    } else {
      apply();
    }
  }

  void _armLoadTimer() {
    _loadTimer?.cancel();
    if (_ready) return;
    _loadTimer = Timer(WhereMapBox.loadTimeout, _onLoadTimeout);
  }

  void _onLoadTimeout() {
    if (!mounted || _ready) return;
    setState(() {
      if (!_autoRetried) {
        // Build the map again once (a new platform view, a new request).
        _autoRetried = true;
        _attempt++;
      } else {
        _failed = true;
      }
    });
    if (!_failed) _armLoadTimer();
  }

  void _retry() {
    setState(() {
      _failed = false;
      _attempt++;
    });
    _armLoadTimer();
  }

  void _updateRing() {
    final show = _focus.hasFocus && InputModality.keyboardActive.value;
    if (show != _showRing) setState(() => _showRing = show);
  }

  void _dropAtCenter() {
    if (!widget.interactive || !_ready) return;
    final c = _controller.center();
    if (c != null) widget.onDropAtCenter(c);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.space) {
      _dropAtCenter();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      _controller.panBy(-_panStep, 0);
    } else if (key == LogicalKeyboardKey.arrowRight) {
      _controller.panBy(_panStep, 0);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _controller.panBy(0, -_panStep);
    } else if (key == LogicalKeyboardKey.arrowDown) {
      _controller.panBy(0, _panStep);
    } else if (key == LogicalKeyboardKey.add ||
        key == LogicalKeyboardKey.numpadAdd ||
        key == LogicalKeyboardKey.equal) {
      _controller.zoomIn();
    } else if (key == LogicalKeyboardKey.minus ||
        key == LogicalKeyboardKey.numpadSubtract) {
      _controller.zoomOut();
    } else {
      return KeyEventResult.ignored; // e.g. Esc bubbles up to the panel
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    const offset = AppSizes.focusRingWidth + AppSizes.focusRingGap;
    final ringOffset = widget.focusRingInside ? 0.0 : -offset;
    final radius = widget.borderRadius;
    return Semantics(
      container: true,
      label: widget.semanticLabel,
      value: widget.semanticValue,
      onTap: widget.interactive ? _dropAtCenter : null,
      onTapHint: widget.interactive ? widget.semanticHint : null,
      child: Focus(
        focusNode: _focus,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(radius),
                  border: Border.all(
                    width: AppSizes.borderWidth,
                    color: AppColors.borderStrong,
                  ),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ExcludeSemantics(
                      child: KeyedSubtree(
                        key: ValueKey('map-attempt-$_attempt'),
                        child: widget.mapBuilder(
                          context,
                          widget.config,
                          widget.controller,
                        ),
                      ),
                    ),
                    // Read after the map was built: a map that is ready at
                    // once never shows the cover.
                    Builder(
                      builder: (context) => _ready
                          ? const SizedBox.shrink()
                          : PointerInterceptor(
                              child: _MapLoadCover(
                                failed: _failed,
                                labels: widget.loadLabels,
                                onRetry: _retry,
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
            if (widget.expandButton != null)
              Positioned(
                top: AppSpacing.s8,
                left: AppSpacing.s8,
                child: PointerInterceptor(child: widget.expandButton!),
              ),
            if (widget.showZoomButtons)
              Positioned(
                top: AppSpacing.s8,
                right: AppSpacing.s8,
                child: PointerInterceptor(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppIconButton(
                        icon: LucideIcons.plus,
                        semanticLabel: widget.zoomInLabel,
                        size: widget.zoomButtonSize,
                        onPressed: _controller.zoomIn,
                      ),
                      const SizedBox(height: AppSpacing.s8),
                      AppIconButton(
                        icon: LucideIcons.minus,
                        semanticLabel: widget.zoomOutLabel,
                        size: widget.zoomButtonSize,
                        onPressed: _controller.zoomOut,
                      ),
                    ],
                  ),
                ),
              ),
            if (_showRing)
              Positioned(
                key: const ValueKey('where-map-focus-ring'),
                left: ringOffset,
                top: ringOffset,
                right: ringOffset,
                bottom: ringOffset,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(
                        widget.focusRingInside
                            ? radius
                            : focusRingRadius(radius),
                      ),
                      border: Border.all(
                        color: AppColors.accentText,
                        width: AppSizes.focusRingWidth,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Opaque cover over a map that is not ready yet (A12.3): "Loading the
/// map", or after the retries "The map could not be loaded" with a
/// "Try again" button. It takes every click, so no pin can be placed on a
/// map that is not there.
class _MapLoadCover extends StatelessWidget {
  const _MapLoadCover({
    required this.failed,
    required this.labels,
    required this.onRetry,
  });

  final bool failed;
  final WhereMapLoadLabels labels;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return AbsorbPointer(
      absorbing: !failed,
      child: ColoredBox(
        key: ValueKey(failed ? 'map-load-failed' : 'map-loading'),
        color: AppColors.surfaceRaised,
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.s8),
            child: Semantics(
              liveRegion: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!failed)
                    const SizedBox.square(
                      dimension: AppSizes.mapLoadingSpinner,
                      child: CircularProgressIndicator(
                        strokeWidth: AppSizes.mapLoadingSpinnerStroke,
                        color: AppColors.accentText,
                      ),
                    ),
                  if (!failed) const SizedBox(height: AppSpacing.s8),
                  Text(
                    failed ? labels.failed : labels.loading,
                    textAlign: TextAlign.center,
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  if (failed) ...[
                    const SizedBox(height: AppSpacing.s8),
                    AppButton(
                      key: const ValueKey('map-retry'),
                      label: labels.retry,
                      variant: AppButtonVariant.secondary,
                      size: AppButtonSize.small,
                      onPressed: onRetry,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
