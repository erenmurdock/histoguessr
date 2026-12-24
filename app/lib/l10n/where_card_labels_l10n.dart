import '../core/map/coordinate_format.dart';
import '../core/widgets/where_card.dart';
import 'app_localizations.dart';

extension WhereLabelsL10n on AppLocalizations {
  WhereLabels get whereLabels => WhereLabels(
    title: whereTitle,
    maxPoints: whereMaxPoints,
    hint: whereHint,
    mapSemanticLabel: whereMapSemanticLabel,
    mapSemanticHint: whereMapSemanticHint,
    zoomIn: whereZoomIn,
    zoomOut: whereZoomOut,
    expand: whereExpand,
    expandedPlaceholder: whereExpandedPlaceholder,
    noPin: whereNoPin,
    nearPlace: whereNearPlace,
    nearestPlace: whereNearestPlace,
    mapLoading: whereMapLoading,
    mapFailed: whereMapFailed,
    mapRetry: whereMapRetry,
    coordinates: CoordinateLabels(
      north: coordNorth,
      south: coordSouth,
      east: coordEast,
      west: coordWest,
    ),
  );
}
