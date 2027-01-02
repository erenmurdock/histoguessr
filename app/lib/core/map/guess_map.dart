import 'package:flutter/widgets.dart';

import 'caption_layout.dart';
import 'geo_point.dart';
import 'map_overlay.dart';
import 'nearest_place.dart';
import 'player_pins.dart';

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
    this.fitPadding,
    this.captionReserve,
    this.attributionTop = false,
    this.attributionRightInset = 0,
    this.worldCamera,
    this.attributionEnd = false,
    this.playerStyle = PlayerPinStyle.desktop,
  });

  /// The attribution sits at the right edge (A13.6: the answer card owns the
  /// bottom left corner of the room's result map).
  final bool attributionEnd;

  /// Measures of the [GuessMapOverlay.players] pins.
  final PlayerPinStyle playerStyle;

  /// Opening view without a region ([initialBounds] null) for a map of the
  /// given size (the game: `worldOpeningCamera`); null = a fixed world view
  /// (the admin form). The map shows it anew when its size changes, unless
  /// the player has moved the map or set a pin.
  final GuessCameraSnapshot Function(Size map)? worldCamera;

  /// The attribution sits at the top edge (A12.4b phone guess map: the place
  /// label and the full-screen button own the bottom), leaving
  /// [attributionRightInset] free for the +/- column.
  final bool attributionTop;
  final double attributionRightInset;

  /// Result view (A12.2): parts of the map the pin captions and the distance
  /// pill keep clear of (map buttons, attribution); once the camera stops the
  /// map moves the captions with [placeResultCaptions]. Null = captions stay
  /// above their pins.
  final MapReservedAreas? captionReserve;

  /// Room kept free around what the camera fits (result view: the pin
  /// captions and the map buttons, A12.2); null = 48 px on every side. The
  /// map never lets one side take more than [maxFitPaddingShare] of it.
  final EdgeInsets? fitPadding;

  static const double maxFitPaddingShare = 0.35;

  /// [fitPadding] limited to what a map of [size] can give.
  static EdgeInsets clampFitPadding(EdgeInsets padding, Size size) {
    double side(double v, double extent) =>
        v.clamp(0.0, extent * maxFitPaddingShare).toDouble();
    return EdgeInsets.fromLTRB(
      side(padding.left, size.width),
      side(padding.top, size.height),
      side(padding.right, size.width),
      side(padding.bottom, size.height),
    );
  }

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

  /// Completes once everything asked of the map so far (the latest overlay:
  /// pins, captions and line removed or drawn; a camera reset) is applied
  /// AND the map has drawn that state at least once (A12.3: the cover over
  /// a new round's map waits for this).
  Future<void> settled();
}

/// Camera of the map (centre + zoom), kept across a rebuild of the platform
/// view (A5.3c: the map moves between the card and the enlarged panel).
class GuessCameraSnapshot {
  const GuessCameraSnapshot(this.center, this.zoom);

  final GeoPoint center;
  final double zoom;
}

/// Handle the card holds; the map attaches its [GuessMapDelegate] to it.
class GuessMapController {
  GuessMapDelegate? _delegate;

  /// Last camera written by the map when it went away; a new map instance
  /// opens there instead of on the region box. Null until a map is disposed.
  GuessCameraSnapshot? savedCamera;

  /// Last result animation values; a map that attaches later (the single map
  /// moves between the card and the enlarged panel) starts from these.
  /// Defaults = fully drawn, so a map that never animates shows everything.
  double resultLineProgress = 1;
  double resultReveal = 1;

  bool get isAttached => _delegate != null;

  /// The attached map has its style and its place-name language and takes
  /// clicks (A12.3). False while a map is loading, after it went away and
  /// for a new map instance until it reports itself ready. Changes come
  /// from the map, also in the middle of a build: listeners must not
  /// rebuild synchronously.
  final ValueNotifier<bool> ready = ValueNotifier<bool>(false);

  void attach(GuessMapDelegate delegate) {
    if (!identical(_delegate, delegate)) ready.value = false;
    _delegate = delegate;
  }

  void detach(GuessMapDelegate delegate) {
    if (identical(_delegate, delegate)) {
      _delegate = null;
      ready.value = false;
    }
  }

  /// The map [delegate] is ready (style loaded, language set).
  void reportReady(GuessMapDelegate delegate) {
    if (identical(_delegate, delegate)) ready.value = true;
  }

  /// See [GuessMapDelegate.settled]; at once when no map is attached.
  Future<void> settled() => _delegate?.settled() ?? Future<void>.value();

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
