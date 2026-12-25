import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../map/caption_layout.dart';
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
import '../theme/card_density.dart';
import 'app_card.dart';
import 'app_icon_button.dart';
import 'where_map_box.dart';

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
    required this.mapLoading,
    required this.mapFailed,
    required this.mapRetry,
    this.expand,
    this.expandedPlaceholder,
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

  /// Map loading cover (A12.3): "Harita yükleniyor", "Harita yüklenemedi",
  /// "Tekrar dene".
  final String mapLoading;
  final String mapFailed;
  final String mapRetry;

  WhereMapLoadLabels get mapLoad => WhereMapLoadLabels(
    loading: mapLoading,
    failed: mapFailed,
    retry: mapRetry,
  );

  /// "Enlarge map" (null = the card has no such button).
  final String? expand;

  /// Text of the placeholder shown while the map is enlarged.
  final String? expandedPlaceholder;
}

/// Map configuration shared by the card's map and the enlarged panel's map.
GuessMapConfig buildWhereMapConfig({
  required GeoPoint? selected,
  required WhereResult? result,
  required String? regionId,
  required String languageCode,
  required ValueChanged<GeoPoint> onChanged,
  EdgeInsets? fitPadding,
  MapReservedAreas? captionReserve,
  bool attributionTop = false,
  double attributionRightInset = 0,
  GuessCameraSnapshot Function(Size map)? worldCamera,
}) {
  return GuessMapConfig(
    fitPadding: fitPadding,
    captionReserve: captionReserve,
    attributionTop: attributionTop,
    attributionRightInset: attributionRightInset,
    initialBounds: boundsForRegion(regionId),
    worldCamera: worldCamera,
    overlay: buildMapOverlay(selected: selected, result: result),
    tapEnabled: result == null,
    languageCode: languageCode,
    onTap: (p) {
      if (result == null) onChanged(p);
    },
  );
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
    this.density = CardDensity.normal,
    this.showInfo = true,
    this.mapKey,
    this.mapExpanded = false,
    this.onExpand,
    this.expandFocusNode,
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

  /// Width / height of the map box (design: 2:1); the box height is never
  /// below [AppSizes.whereMapMinHeight].
  final double mapAspectRatio;

  /// Short windows: leaves out the explanatory sentence under the title.
  final bool showHint;

  /// Short windows (A5.4): see [CardDensity] (hint hidden from compact, less
  /// spacing from tight, a 160 px map and a flatter info row at tiny).
  final CardDensity density;

  /// false = the pin / place info row under the map is left out (the lowest
  /// windows while hints are open); the map's Semantics value keeps it.
  final bool showInfo;

  /// Key of the [WhereMapBox]; the same key on the enlarged panel's box lets
  /// the single map instance move between the two (A5.3c).
  final GlobalKey? mapKey;

  /// true while the map lives in the enlarged panel: a quiet placeholder is
  /// shown instead.
  final bool mapExpanded;

  /// "Enlarge map" button at the map's top left; null = no button.
  final VoidCallback? onExpand;

  /// Focus node of the "Enlarge map" button (focus returns here on close).
  final FocusNode? expandFocusNode;

  @override
  State<WhereCard> createState() => _WhereCardState();
}

class _WhereCardState extends State<WhereCard> {
  GuessMapController? _ownController;
  GuessMapController get _controller =>
      widget.controller ?? (_ownController ??= GuessMapController());

  NearestPlace? _place;
  int _resolveToken = 0;

  bool get _isResult => widget.result != null;

  bool get _hintHidden => !widget.showHint || widget.density.hidesHints;

  @override
  void initState() {
    super.initState();
    if (widget.selected != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _resolvePlace());
    }
  }

  @override
  void didUpdateWidget(WhereCard old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) _resolvePlace();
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
    final d = widget.density;
    final gap = SizedBox(
      height: switch (d) {
        CardDensity.normal || CardDensity.compact => AppSpacing.s12,
        CardDensity.tight => AppSpacing.s10,
        CardDensity.tiny => AppSpacing.s8,
      },
    );
    return AppCard(
      padding: EdgeInsets.all(d.cardPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                l.title,
                style: d.isTiny
                    ? AppTextStyles.title3Compact
                    : AppTextStyles.title2,
              ),
              Text(
                l.maxPoints,
                style: AppTextStyles.caption.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
          gap,
          if (widget.showHint && !d.hidesHints) ...[
            Text(
              l.hint,
              style: AppTextStyles.caption.copyWith(color: AppColors.textMuted),
            ),
            gap,
          ],
          // 2:1 by design, but never lower than the minimum height.
          LayoutBuilder(
            builder: (context, box) {
              final byRatio = box.maxWidth / widget.mapAspectRatio;
              return SizedBox(
                height: d.isTiny
                    ? AppSizes.whereMapTinyHeight
                    : (byRatio < AppSizes.whereMapMinHeight
                          ? AppSizes.whereMapMinHeight
                          : byRatio),
                child: widget.mapExpanded ? _placeholder() : _mapBox(),
              );
            },
          ),
          if (widget.showInfo) ...[gap, _infoRow()],
        ],
      ),
    );
  }

  Widget _mapBox() {
    final l = widget.labels;
    final expandLabel = l.expand;
    return WhereMapBox(
      key: widget.mapKey,
      config: buildWhereMapConfig(
        selected: widget.selected,
        result: widget.result,
        regionId: widget.regionId,
        languageCode: widget.languageCode,
        onChanged: widget.onChanged,
      ),
      mapBuilder: widget.mapBuilder,
      controller: _controller,
      semanticLabel: _hintHidden
          ? '${l.mapSemanticLabel}. ${l.hint}'
          : l.mapSemanticLabel,
      semanticValue: _semanticValue(),
      semanticHint: l.mapSemanticHint,
      zoomInLabel: l.zoomIn,
      zoomOutLabel: l.zoomOut,
      loadLabels: l.mapLoad,
      interactive: !_isResult,
      onDropAtCenter: widget.onChanged,
      expandButton: widget.onExpand == null || expandLabel == null
          ? null
          : AppIconButton(
              icon: LucideIcons.maximize2,
              semanticLabel: expandLabel,
              size: AppIconButtonSize.small36,
              focusNode: widget.expandFocusNode,
              onPressed: widget.onExpand,
            ),
    );
  }

  /// Shown instead of the map while it lives in the enlarged panel.
  Widget _placeholder() {
    return Container(
      key: const ValueKey('where-map-placeholder'),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.surfaceRaised,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          width: AppSizes.borderWidth,
          color: AppColors.borderStrong,
        ),
      ),
      child: Text(
        widget.labels.expandedPlaceholder ?? '',
        style: AppTextStyles.caption.copyWith(color: AppColors.textMuted),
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
      padding: EdgeInsets.symmetric(
        vertical: widget.density.isTiny ? AppSpacing.s6 : AppSpacing.s10,
        horizontal: AppSpacing.s12,
      ),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(AppRadius.card),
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
            color: AppColors.accentText,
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
