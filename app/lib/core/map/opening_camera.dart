import 'dart:math' as math;
import 'dart:ui' show Size;

import 'geo_point.dart';
import 'guess_map.dart';
import 'result_camera.dart' show latitudeOf, mercatorY;

/// Opening view of the guess map when the game has no region (R1): every
/// inhabited continent. The middle meridian puts the edge of the world into
/// the Bering Strait, so no continent is cut in two; the latitude is the
/// middle (on the Mercator map) of [_south] and [_north].
const double _centerLng = 10;

/// What must be seen: from below New Zealand to above Reykjavik.
const double _south = -47;
const double _north = 68;

/// The world is this wide (and high) at zoom 0.
const double _worldSize = 512;

const double _minZoom = -2;

double _log2(double v) => math.log(v) / math.ln2;

/// The camera for a guess map of size [map] without a region: as close as
/// shows one whole world from side to side and [_south] to [_north] from top
/// to bottom.
///
/// MapLibre never lets the map be higher than the world, so a tall map (a
/// phone's full-screen map) fills its height and shows the middle of the
/// world; the returned camera is the one the map really takes.
GuessCameraSnapshot worldOpeningCamera(Size map) {
  final top = mercatorY(_north);
  final bottom = mercatorY(_south);
  final middle = (top + bottom) / 2;
  if (map.isEmpty) {
    return GuessCameraSnapshot(GeoPoint(latitudeOf(middle), _centerLng), 0);
  }
  final fit = math.min(
    _log2(map.width / _worldSize),
    _log2(map.height / (bottom - top) / _worldSize),
  );
  final zoom = math.max(
    math.max(fit, _log2(map.height / _worldSize)),
    _minZoom,
  );
  final half = map.height / (2 * _worldSize * math.pow(2, zoom));
  final y = half >= 0.5 ? 0.5 : middle.clamp(half, 1 - half).toDouble();
  return GuessCameraSnapshot(GeoPoint(latitudeOf(y), _centerLng), zoom);
}

/// Whether the map still shows its opening view, i.e. the player has not
/// moved it: then a map that changes its size opens anew for that size.
class OpeningWatch {
  GuessCameraSnapshot? _shown;
  bool _moving = false;

  /// The opening for a new size is asked for but not there yet; what the map
  /// shows meanwhile is not the player's doing.
  void expect() => _moving = true;

  /// The map stands at its opening view, [camera].
  void opened(GuessCameraSnapshot? camera) {
    _shown = camera;
    _moving = false;
  }

  /// The camera is somewhere else on purpose (a region, a result, a button).
  void left() {
    _shown = null;
    _moving = false;
  }

  /// True while [now] is the opening view.
  bool untouched(GuessCameraSnapshot? now) {
    if (_moving) return true;
    final shown = _shown;
    if (shown == null || now == null) return false;
    return (now.zoom - shown.zoom).abs() < 0.01 &&
        (now.center.lat - shown.center.lat).abs() < 0.5 &&
        (now.center.lng - shown.center.lng).abs() < 0.5;
  }
}
