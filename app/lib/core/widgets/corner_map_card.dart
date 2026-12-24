import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../map/guess_map.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'app_icon_button.dart';
import 'input_modality.dart';

/// Already-localized texts of [CornerMapCard].
class CornerMapLabels {
  const CornerMapLabels({
    required this.title,
    required this.enlarge,
    required this.shrink,
  });

  /// "Nerede?"
  final String title;
  final String enlarge;
  final String shrink;
}

enum CornerMapState { base, hover, enlarged }

/// Size of the card for a [CornerMapState] (A12.2), clamped to [limit] (the
/// photo area between the top boxes and the dock). base and hover keep the
/// map at [AppSizes.cornerMapAspect]; enlarged is
/// [AppSizes.cornerMapEnlargedShare] of [area] in both directions.
Size cornerMapCardSize(CornerMapState state, Size area, Size limit) {
  const chrome = AppSizes.cornerMapPadding * 2 + AppSizes.cornerMapFooterHeight;
  const side = AppSizes.cornerMapPadding * 2;
  Size byWidth(double width) {
    var w = width;
    var h = (w - side) / AppSizes.cornerMapAspect + chrome;
    if (h > limit.height) {
      h = limit.height;
      w = (h - chrome) * AppSizes.cornerMapAspect + side;
    }
    if (w > limit.width) {
      w = limit.width;
      h = (w - side) / AppSizes.cornerMapAspect + chrome;
    }
    return Size(w, h);
  }

  return switch (state) {
    CornerMapState.base => byWidth(AppSizes.cornerMapBaseWidth),
    CornerMapState.hover => byWidth(AppSizes.cornerMapHoverWidth),
    CornerMapState.enlarged => () {
      final base = byWidth(AppSizes.cornerMapHoverWidth);
      final w = math.max(
        base.width,
        math.min(area.width * AppSizes.cornerMapEnlargedShare, limit.width),
      );
      final h = math.max(
        base.height,
        math.min(area.height * AppSizes.cornerMapEnlargedShare, limit.height),
      );
      return Size(w, h);
    }(),
  };
}

/// Map viewport inside a card of [card] size.
Size cornerMapViewport(Size card) => Size(
  math.max(0, card.width - AppSizes.cornerMapPadding * 2),
  math.max(
    0,
    card.height -
        AppSizes.cornerMapPadding * 2 -
        AppSizes.cornerMapFooterHeight,
  ),
);

/// Map card in the bottom-right corner of the desktop guess photo (A12.2).
///
/// 316 px; the pointer over it (or keyboard focus inside it) grows it to
/// 520 px, and 400 ms after the pointer left it shrinks back. The enlarge
/// button makes it [AppSizes.cornerMapEnlargedShare] of the photo area until
/// pressed again or Esc.
///
/// The map below Flutter is a platform view: Flutter's own hover events are
/// not reliable over it, so the map reports activity through [controller]:
/// a pointer move over the map counts as the pointer entering the card (it
/// grows it); a camera move never grows it (programmatic moves report it too:
/// opening, region fit, new round) and only keeps an already pending shrink
/// waiting, which covers the user dragging the map.
///
/// The map is laid out at a fixed size while the card animates (clipped,
/// centred): growing resizes it once to the target at the start, shrinking
/// once at the end, so MapLibre does not resize on every frame.
class CornerMapCard extends StatefulWidget {
  const CornerMapCard({
    super.key,
    required this.map,
    required this.controller,
    required this.area,
    required this.limit,
    required this.labels,
    this.placeText,
    this.resetKey,
    this.enabled = true,
    this.enlargeFocusNode,
  });

  /// Builds the map (the one [GlobalKey]ed map box) with the enlarge button
  /// for its top-left corner.
  final Widget Function(BuildContext context, Widget? enlargeButton) map;
  final GuessMapController controller;

  /// The photo area (for the enlarged share) and the room the card may take.
  final Size area;
  final Size limit;
  final CornerMapLabels labels;
  final String? placeText;

  /// A change (new round) sends the card back to its base size at once.
  final Object? resetKey;

  /// false (submitting): base size, no growing, no enlarge button.
  final bool enabled;
  final FocusNode? enlargeFocusNode;

  @override
  State<CornerMapCard> createState() => CornerMapCardState();
}

class CornerMapCardState extends State<CornerMapCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: AppSizes.cornerMapResize,
    value: 1,
  );
  FocusNode? _ownEnlargeFocus;
  FocusNode get _enlargeFocus =>
      widget.enlargeFocusNode ?? (_ownEnlargeFocus ??= FocusNode());

  bool _pointerInside = false;
  bool _focusInside = false;
  bool _enlarged = false;
  Timer? _shrinkTimer;

  /// Hover state as shown (it stays on until the shrink timer fires).
  bool _hoverShown = false;

  Size _from = Size.zero;
  Size _to = Size.zero;
  Size _mapSize = Size.zero;

  CornerMapState get state => _enlarged
      ? CornerMapState.enlarged
      : _hoverShown
      ? CornerMapState.hover
      : CornerMapState.base;

  @override
  void initState() {
    super.initState();
    InputModality.attach();
    widget.controller.addActivityListener(_onActivity);
    _anim.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        final target = cornerMapViewport(_to);
        if (target != _mapSize) setState(() => _mapSize = target);
      }
    });
  }

  @override
  void didUpdateWidget(CornerMapCard oldWidget) {
    final old = oldWidget;
    super.didUpdateWidget(old);
    if (!identical(old.controller, widget.controller)) {
      old.controller.removeActivityListener(_onActivity);
      widget.controller.addActivityListener(_onActivity);
    }
    if (old.resetKey != widget.resetKey || (old.enabled && !widget.enabled)) {
      _shrinkTimer?.cancel();
      _enlarged = false;
      _hoverShown = false;
      _pointerInside = false;
      _jumpTo(_target());
    }
  }

  @override
  void dispose() {
    _shrinkTimer?.cancel();
    widget.controller.removeActivityListener(_onActivity);
    InputModality.detach();
    _anim.dispose();
    _ownEnlargeFocus?.dispose();
    super.dispose();
  }

  // ---- state changes --------------------------------------------------------

  void _onActivity(GuessMapActivity activity) {
    if (!mounted || !widget.enabled) return;
    switch (activity) {
      case GuessMapActivity.pointerMove:
        _enter();
      case GuessMapActivity.cameraMove:
        // Only a pending shrink waits longer (the user is dragging).
        if (_shrinkTimer?.isActive ?? false) _scheduleShrink();
    }
  }

  void _enter() {
    _pointerInside = true;
    _shrinkTimer?.cancel();
    if (!_hoverShown) {
      setState(() => _hoverShown = true);
      _animateTo(_target());
    }
  }

  void _exit() {
    _pointerInside = false;
    if (_hoverShown && !_keyboardFocusInside) _scheduleShrink();
  }

  bool get _keyboardFocusInside =>
      _focusInside && InputModality.keyboardActive.value;

  void _scheduleShrink() {
    _shrinkTimer?.cancel();
    _shrinkTimer = Timer(AppSizes.cornerMapShrinkDelay, () {
      if (!mounted || _pointerInside || _keyboardFocusInside) return;
      setState(() => _hoverShown = false);
      _animateTo(_target());
    });
  }

  void _onFocusChange(bool focused) {
    _focusInside = focused;
    if (!widget.enabled) return;
    if (focused && InputModality.keyboardActive.value) {
      _shrinkTimer?.cancel();
      if (!_hoverShown) {
        setState(() => _hoverShown = true);
        _animateTo(_target());
      }
    } else if (!focused && !_pointerInside && _hoverShown) {
      _scheduleShrink();
    }
  }

  void toggleEnlarged() {
    if (!widget.enabled) return;
    setState(() => _enlarged = !_enlarged);
    _animateTo(_target());
    if (!_enlarged) {
      if (!_pointerInside && !_keyboardFocusInside) _scheduleShrink();
      _enlargeFocus.requestFocus();
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape &&
        _enlarged) {
      toggleEnlarged();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // ---- sizes ----------------------------------------------------------------

  Size _target() => cornerMapCardSize(
    widget.enabled ? state : CornerMapState.base,
    widget.area,
    widget.limit,
  );

  Size get _current {
    if (_from == Size.zero) return _to;
    final t = Curves.easeOut.transform(_anim.value);
    return Size.lerp(_from, _to, t)!;
  }

  void _jumpTo(Size target) {
    // Sizes first: the status listener (completed) then has nothing to do.
    _from = target;
    _to = target;
    _mapSize = cornerMapViewport(target);
    _anim.value = 1;
  }

  void _animateTo(Size target) {
    if (target == _to) return;
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduce) {
      setState(() => _jumpTo(target));
      return;
    }
    final now = _current;
    final viewport = cornerMapViewport(target);
    setState(() {
      _from = now;
      _to = target;
      // Growing: the map takes its final size now; shrinking: it keeps the
      // bigger size until the card has closed around it.
      if (viewport.width >= _mapSize.width &&
          viewport.height >= _mapSize.height) {
        _mapSize = viewport;
      } else {
        _mapSize = Size(
          math.max(_mapSize.width, viewport.width),
          math.max(_mapSize.height, viewport.height),
        );
      }
    });
    _anim.forward(from: 0);
  }

  // ---- build ----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final target = _target();
    if (_to == Size.zero) {
      _jumpTo(target);
    } else if (target != _to && !_anim.isAnimating) {
      // The window (area / limit) changed: follow without animation.
      _jumpTo(target);
    }
    final l = widget.labels;
    final enlargeButton = widget.enabled
        ? AppIconButton(
            key: const ValueKey('corner-map-enlarge'),
            icon: _enlarged ? LucideIcons.minimize2 : LucideIcons.maximize2,
            semanticLabel: _enlarged ? l.shrink : l.enlarge,
            size: AppIconButtonSize.medium44,
            focusNode: _enlargeFocus,
            onPressed: toggleEnlarged,
          )
        : null;
    final map = widget.map(context, enlargeButton);
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: _onFocusChange,
      onKeyEvent: _onKey,
      child: MouseRegion(
        onEnter: (_) {
          if (widget.enabled) _enter();
        },
        onExit: (_) {
          if (widget.enabled) _exit();
        },
        child: Listener(
          onPointerDown: (_) {
            if (widget.enabled) _enter();
          },
          child: AnimatedBuilder(
            animation: _anim,
            child: map,
            builder: (context, child) {
              final size = _current;
              final viewport = cornerMapViewport(size);
              return SizedBox(
                key: const ValueKey('corner-map-card'),
                width: size.width,
                height: size.height,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(AppRadius.card),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSizes.cornerMapPadding),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: viewport.width,
                          height: viewport.height,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(
                              AppRadius.input,
                            ),
                            child: OverflowBox(
                              alignment: Alignment.center,
                              minWidth: _mapSize.width,
                              maxWidth: _mapSize.width,
                              minHeight: _mapSize.height,
                              maxHeight: _mapSize.height,
                              child: child,
                            ),
                          ),
                        ),
                        _footer(l),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _footer(CornerMapLabels l) {
    return SizedBox(
      height: AppSizes.cornerMapFooterHeight,
      child: Padding(
        padding: const EdgeInsets.only(
          left: AppSpacing.s6,
          right: AppSpacing.s6,
          top: AppSpacing.s4,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(l.title, style: AppTextStyles.title3, maxLines: 1),
            if (widget.placeText != null) ...[
              const SizedBox(width: AppSpacing.s10),
              Expanded(
                child: Text(
                  widget.placeText!,
                  key: const ValueKey('corner-map-place'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.label.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
