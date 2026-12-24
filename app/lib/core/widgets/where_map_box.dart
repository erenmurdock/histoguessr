import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../map/geo_point.dart';
import '../map/guess_map.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import 'app_icon_button.dart';
import 'input_modality.dart';
import 'interactive_surface.dart';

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

  GuessMapController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    InputModality.attach();
    _focus.addListener(_updateRing);
    InputModality.keyboardActive.addListener(_updateRing);
  }

  @override
  void dispose() {
    _focus.removeListener(_updateRing);
    _focus.dispose();
    InputModality.keyboardActive.removeListener(_updateRing);
    InputModality.detach();
    super.dispose();
  }

  void _updateRing() {
    final show = _focus.hasFocus && InputModality.keyboardActive.value;
    if (show != _showRing) setState(() => _showRing = show);
  }

  void _dropAtCenter() {
    if (!widget.interactive) return;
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
                child: ExcludeSemantics(
                  child: widget.mapBuilder(
                    context,
                    widget.config,
                    widget.controller,
                  ),
                ),
              ),
            ),
            if (widget.expandButton != null)
              Positioned(
                top: AppSpacing.s8,
                left: AppSpacing.s8,
                child: PointerInterceptor(child: widget.expandButton!),
              ),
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
