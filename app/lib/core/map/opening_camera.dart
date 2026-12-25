import 'dart:math' as math;
import 'dart:ui' show Size;

import 'geo_point.dart';
import 'guess_map.dart';
import 'result_camera.dart' show mercatorY;

/// Centre of the phone's opening view when the game has no region (A12.4d):
/// Europe, Turkey, the Mediterranean and North Africa.
const GeoPoint phoneOpeningCenter = GeoPoint(42, 22);

/// The view reaches about this far south, however low the map is.
const double _openingSouth = 17;

const double _minZoom = 1;
const double _maxZoom = 2;

/// Opening camera of the phone's guess map without a region: the centre is
/// fixed, the zoom follows the height of the map (the small map is about 180
/// to 220 px high), so North Africa stays in view on every phone.
GuessCameraSnapshot phoneOpeningCamera(Size map) {
  final half = mercatorY(_openingSouth) - mercatorY(phoneOpeningCenter.lat);
  final zoom = map.height <= 0
      ? _minZoom
      : math.log(map.height / (2 * half * 512)) / math.ln2;
  return GuessCameraSnapshot(
    phoneOpeningCenter,
    zoom.clamp(_minZoom, _maxZoom).toDouble(),
  );
}
