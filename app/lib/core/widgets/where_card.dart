import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../map/coordinate_format.dart';
import '../map/geo_point.dart';
import '../map/guess_map.dart';
import '../map/map_overlay.dart';
import '../map/map_regions.dart';
import '../map/nearest_place.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'app_card.dart';
import 'app_icon_button.dart';
import 'input_modality.dart';
import 'interactive_surface.dart';

/// Already-localized texts of [WhereCard].
class WhereLabels {
  const WhereLabels({
    required this.title,
    required this.maxPoints,
    required this.hint,
    required this.mapSemanticLabel,
    required this.mapSemanticHint,
    required this.zoomIn,
    required this.zoomOut,
    required this.noPin,
    required this.nearPlace,
    required this.nearestPlace,
    required this.coordinates,
  });

  final String title;
  final String maxPoints;
  final String hint;

  /// Semantics label of the map region.
  final String mapSemanticLabel;

  /// Semantics action text: drop the pin at the map centre.
  final String mapSemanticHint;
  final String zoomIn;
  final String zoomOut;

  /// Info row text while no pin is placed.
  final String noPin;

  /// "NAME civarı" / "Near NAME".
  final String Function(String name) nearPlace;

  /// "En yakın: NAME" / "Nearest: NAME".
  final String Function(String name) nearestPlace;
  final CoordinateLabels coordinates;
}

/// "Where?" card: map with a single pin, zoom buttons and an info row with the
/// nearest place and the coordinates.
///
/// Controlled: the pin position ([selected]) and [onChanged] come from the
/// parent. With [result] the card is in result mode: the correct point, a
/// line, an optional acceptance ring are shown, the camera fits them and a
/// click no longer moves the pin.
///
/// The map is a platform view, so it is built by [mapBuilder] behind the
/// [GuessMapConfig] / [GuessMapController] abstraction; widget tests plug in a
/// fake. The real one is `MapLibreGuessMap.builder` (core/map).
class WhereCard extends StatefulWidget {
  const WhereCard({
    super.key,
    required this.selected,
    required this.onChanged,
    required this.labels,
    required this.languageCode,
    required this.mapBuilder,
    this.regionId,
    this.result,
    this.controller,
    this.onPlaceChanged,
    this.mapAspectRatio = 2,
    this.showHint = true,
  });

  final GeoPoint? selected;
  final ValueChanged<GeoPoint> onChanged;
  final WhereLabels labels;

  /// "tr" or "en": language of place names on the map and in the info row.
  final String languageCode;
  final GuessMapBuilder mapBuilder;

  /// Database region id (turkey, europe, ...); null = world view.
  final String? regionId;

  /// Non-null = result mode.
  final WhereResult? result;

  /// Optional external handle (tests, or a parent that wants to drive zoom).
  final GuessMapController? controller;

  /// Called (after the frame) with the info-row place text, or null when
  /// there is no pin or no place; lets a parent echo the selection.
  final ValueChanged<String?>? onPlaceChanged;

  /// Width / height of the map box (design: 2:1). A parent short on height
  /// may pass a wider ratio.
  final double mapAspectRatio;

  /// Short windows: leaves out the explanatory sentence under the title.
  final bool showHint;

  @override
  State<WhereCard> createState() => _WhereCardState();
}

class _WhereCardState extends State<WhereCard> {
  static const double _panStep = 80;

  GuessMapController? _ownController;
  GuessMapController get _controller =>
      widget.controller ?? (_ownController ??= GuessMapController());

  late final FocusNode _mapFocus = FocusNode(onKeyEvent: _onKey);
  bool _showRing = false;

  NearestPlace? _place;
  int _resolveToken = 0;

  bool get _isResult => widget.result != null;

  @override
  void initState() {
    super.initState();
    InputModality.attach();
    _mapFocus.addListener(_updateRing);
    InputModality.keyboardActive.addListener(_updateRing);
    if (widget.selected != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _resolvePlace());
    }
  }

  @override
  void didUpdateWidget(WhereCard old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) _resolvePlace();
  }

  @override
  void dispose() {
    _mapFocus.removeListener(_updateRing);
    _mapFocus.dispose();
    InputModality.keyboardActive.removeListener(_updateRing);
    InputModality.detach();
    super.dispose();
  }

  // :focus-visible rule shared with the other components (InputModality).
  void _updateRing() {
    final show = _mapFocus.hasFocus && InputModality.keyboardActive.value;
    if (show != _showRing) setState(() => _showRing = show);
  }

  Future<void> _resolvePlace() async {
    final point = widget.selected;
    final token = ++_resolveToken;
    if (point == null) {
      if (_place != null) setState(() => _place = null);
      _notifyPlace();
      return;
    }
    final candidates = await _controller.placesNear(point);
    // A newer click or a disposed card makes this answer stale.
    if (!mounted || token != _resolveToken) return;
    setState(() {
      _place = pickNearestPlace(
        point,
        candidates,
        languageCode: widget.languageCode,
      );
    });
    _notifyPlace();
  }

  void _notifyPlace() {
    final callback = widget.onPlaceChanged;
    if (callback == null) return;
    final text = _placeText();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) callback(text);
    });
  }

  void _onMapTap(GeoPoint point) {
    if (_isResult) return;
    widget.onChanged(point);
  }

  void _dropAtCenter() {
    if (_isResult) return;
    final c = _controller.center();
    if (c != null) widget.onChanged(c);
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
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  String _coordinateText(GeoPoint p) =>
      formatCoordinate(p, widget.labels.coordinates);

  String? _placeText() {
    final p = _place;
    if (p == null) return null;
    return p.near
        ? widget.labels.nearPlace(p.name)
        : widget.labels.nearestPlace(p.name);
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.labels;
    final overlay = buildMapOverlay(
      selected: widget.selected,
      result: widget.result,
    );
    final config = GuessMapConfig(
      initialBounds: boundsForRegion(widget.regionId),
      overlay: overlay,
      tapEnabled: !_isResult,
      languageCode: widget.languageCode,
      onTap: _onMapTap,
    );

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(l.title, style: AppTextStyles.title2),
              Text(
                l.maxPoints,
                style: AppTextStyles.caption.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s12),
          if (widget.showHint) ...[
            Text(
              l.hint,
              style: AppTextStyles.caption.copyWith(color: AppColors.textMuted),
            ),
            const SizedBox(height: AppSpacing.s12),
          ],
          _mapBox(config),
          const SizedBox(height: AppSpacing.s12),
          _infoRow(),
        ],
      ),
    );
  }

  Widget _mapBox(GuessMapConfig config) {
    final l = widget.labels;
    const offset = AppSizes.focusRingWidth + AppSizes.focusRingGap;
    return Semantics(
      container: true,
      label: l.mapSemanticLabel,
      value: _semanticValue(),
      onTap: _isResult ? null : _dropAtCenter,
      onTapHint: _isResult ? null : l.mapSemanticHint,
      child: Focus(
        focusNode: _mapFocus,
        child: AspectRatio(
          aspectRatio: widget.mapAspectRatio,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadius.r10),
                    border: Border.all(
                      width: AppSizes.borderWidth,
                      color: AppColors.borderStrong,
                    ),
                  ),
                  child: ExcludeSemantics(
                    child: widget.mapBuilder(context, config, _controller),
                  ),
                ),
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
                        semanticLabel: l.zoomIn,
                        size: AppIconButtonSize.small36,
                        onPressed: _controller.zoomIn,
                      ),
                      const SizedBox(height: AppSpacing.s8),
                      AppIconButton(
                        icon: LucideIcons.minus,
                        semanticLabel: l.zoomOut,
                        size: AppIconButtonSize.small36,
                        onPressed: _controller.zoomOut,
                      ),
                    ],
                  ),
                ),
              ),
              if (_showRing)
                Positioned(
                  key: const ValueKey('where-map-focus-ring'),
                  left: -offset,
                  top: -offset,
                  right: -offset,
                  bottom: -offset,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(
                          focusRingRadius(AppRadius.r10),
                        ),
                        border: Border.all(
                          color: AppColors.accentLight,
                          width: AppSizes.focusRingWidth,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _semanticValue() {
    final p = widget.selected;
    if (p == null) return widget.labels.noPin;
    final place = _placeText();
    final coords = _coordinateText(p);
    return place == null ? coords : '$place, $coords';
  }

  Widget _infoRow() {
    final l = widget.labels;
    final p = widget.selected;
    final place = _placeText();

    final String left;
    String? right;
    if (p == null) {
      left = l.noPin;
    } else if (place == null) {
      left = _coordinateText(p); // no place found: coordinates only
    } else {
      left = place;
      right = _coordinateText(p);
    }

    return Container(
      padding: const EdgeInsets.symmetric(
        vertical: AppSpacing.s10,
        horizontal: AppSpacing.s12,
      ),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(AppRadius.r10),
        border: Border.all(
          width: AppSizes.borderWidth,
          color: AppColors.border,
        ),
      ),
      child: Row(
        children: [
          const Icon(
            LucideIcons.mapPin,
            size: AppSizes.icon16,
            color: AppColors.accent,
          ),
          const SizedBox(width: AppSpacing.s8),
          Expanded(
            child: Text(
              left,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.label,
            ),
          ),
          if (right != null) ...[
            const SizedBox(width: AppSpacing.s8),
            Text(
              right,
              maxLines: 1,
              style: AppTextStyles.caption.copyWith(
                color: AppColors.textMuted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
