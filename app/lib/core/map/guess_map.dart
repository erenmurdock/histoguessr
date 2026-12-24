import 'package:flutter/widgets.dart';

import 'geo_point.dart';
import 'map_overlay.dart';
import 'nearest_place.dart';

/// Look of the acceptance-radius ring (A8.3c-2a: the admin form draws a
/// calmer ring than the result view). Null in [GuessMapConfig] = the game's
/// look, unchanged.
class GuessRingStyle {
  const GuessRingStyle({required this.fillOpacity, required this.lineWidth});

  final double fillOpacity;
  final double lineWidth;
}

/// Everything the map needs from the card. The map is a platform view, so the
/// card only talks to this abstraction; widget tests plug in a fake.
class GuessMapConfig {
  const GuessMapConfig({
    required this.overlay,
    required this.tapEnabled,
    required this.languageCode,
    required this.onTap,
    this.initialBounds,
    this.ringStyle,
  });

  /// Region box to open on; null = world view.
  final MapBounds? initialBounds;

  /// Ring look; null = the game's (fill [AppOpacity.halo], 2 px line).
  final GuessRingStyle? ringStyle;
  final GuessMapOverlay overlay;

  /// false in the result view: a click must not move the pin.
  final bool tapEnabled;

  /// App language ("tr", "en") for place names on the map.
  final String languageCode;
  final ValueChanged<GeoPoint> onTap;
}

/// What a concrete map offers to the card.
abstract class GuessMapDelegate {
  void zoomIn();
  void zoomOut();
  void panBy(double dx, double dy);

  /// Back to the opening view (region box, else the world), without animation.
  void resetCamera();

  /// Current map centre, null before the map is ready.
  GeoPoint? center();

  /// Place labels drawn near [point] (no network, from the loaded map data).
  Future<List<PlaceCandidate>> placesNear(GeoPoint point);

  /// Result animation (A5.4): how much of the guess -> answer line is drawn
  /// (0..1) and how far the answer pin / captions have appeared (0..1).
  void setResultProgress({required double line, required double reveal});
}

/// Camera of the map (centre + zoom), kept across a rebuild of the platform
/// view (A5.3c: the map moves between the card and the enlarged panel).
class GuessCameraSnapshot {
  const GuessCameraSnapshot(this.center, this.zoom);

  final GeoPoint center;
  final double zoom;
}

/// Handle the card holds; the map attaches its [GuessMapDelegate] to it.
/// What the user did on the map surface (A12.2, corner map card).
enum GuessMapActivity {
  /// The pointer moved over the map: counts as the pointer entering it.
  pointerMove,

  /// The camera moved. Also fires for programmatic moves (opening, region
  /// fit, new round): it must never grow the card, it only keeps a pending
  /// shrink waiting while the user drags.
  cameraMove,
}

class GuessMapController {
  GuessMapDelegate? _delegate;
  final List<ValueChanged<GuessMapActivity>> _activityListeners = [];

  void addActivityListener(ValueChanged<GuessMapActivity> listener) =>
      _activityListeners.add(listener);

  void removeActivityListener(ValueChanged<GuessMapActivity> listener) =>
      _activityListeners.remove(listener);

  /// Called by the map widget.
  void reportActivity(GuessMapActivity activity) {
    for (final l in List.of(_activityListeners)) {
      l(activity);
    }
  }

  /// Last camera written by the map when it went away; a new map instance
  /// opens there instead of on the region box. Null until a map is disposed.
  GuessCameraSnapshot? savedCamera;

  /// Last result animation values; a map that attaches later (the single map
  /// moves between the card and the enlarged panel) starts from these.
  /// Defaults = fully drawn, so a map that never animates shows everything.
  double resultLineProgress = 1;
  double resultReveal = 1;

  bool get isAttached => _delegate != null;

  void attach(GuessMapDelegate delegate) => _delegate = delegate;

  void detach(GuessMapDelegate delegate) {
    if (identical(_delegate, delegate)) _delegate = null;
  }

  void zoomIn() => _delegate?.zoomIn();
  void zoomOut() => _delegate?.zoomOut();
  void panBy(double dx, double dy) => _delegate?.panBy(dx, dy);

  /// A new round starts: forget the saved camera (it is only for moving the
  /// map between the card and the panel within ONE round) and send a live map
  /// back to its opening view.
  void resetCamera() {
    savedCamera = null;
    _delegate?.resetCamera();
  }

  GeoPoint? center() => _delegate?.center();

  /// Sets the result animation values and forwards them to the map.
  void setResultProgress({required double line, required double reveal}) {
    resultLineProgress = line;
    resultReveal = reveal;
    _delegate?.setResultProgress(line: line, reveal: reveal);
  }

  Future<List<PlaceCandidate>> placesNear(GeoPoint point) async =>
      await _delegate?.placesNear(point) ?? const [];
}

/// Builds the map widget; it must attach itself to [controller].
typedef GuessMapBuilder = Widget Function(
  BuildContext context,
  GuessMapConfig config,
  GuessMapController controller,
);
