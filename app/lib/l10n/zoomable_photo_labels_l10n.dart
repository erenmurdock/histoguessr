import '../core/widgets/zoomable_photo.dart';
import 'app_localizations.dart';

extension ZoomablePhotoLabelsL10n on AppLocalizations {
  ZoomablePhotoLabels get zoomablePhotoLabels => ZoomablePhotoLabels(
    zoomIn: guessZoomIn,
    zoomOut: guessZoomOut,
    fullscreen: guessFullscreen,
    closeFullscreen: guessCloseFullscreen,
    loading: guessImageLoading,
    error: guessImageError,
  );
}
