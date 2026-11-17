import 'geo_point.dart';

/// Size class of a place label, from large area to small.
enum PlaceClass { country, state, city, town, village, neighbourhood, other }

/// Maps an OpenMapTiles `class` (Liberty) or Protomaps `kind` string.
PlaceClass placeClassFromTag(String? tag) => switch (tag) {
  'country' => PlaceClass.country,
  'state' || 'province' || 'region' || 'macroregion' => PlaceClass.state,
  'city' || 'locality' => PlaceClass.city,
  'town' => PlaceClass.town,
  'village' || 'hamlet' => PlaceClass.village,
  'suburb' ||
  'quarter' ||
  'neighbourhood' ||
  'neighborhood' ||
  'borough' ||
  'isolated_dwelling' => PlaceClass.neighbourhood,
  _ => PlaceClass.other,
};

/// A place label found on the map near a click.
class PlaceCandidate {
  const PlaceCandidate({
    required this.point,
    required this.placeClass,
    this.name,
    this.localizedNames = const {},
  });

  final GeoPoint point;
  final PlaceClass placeClass;

  /// Local name (`name`).
  final String? name;

  /// Language code ("tr", "en") to name (`name:tr`, `name:en`).
  final Map<String, String> localizedNames;

  /// Name in [languageCode], else the local name; null when there is none.
  String? nameFor(String languageCode) {
    final localized = localizedNames[languageCode];
    if (localized != null && localized.trim().isNotEmpty) return localized;
    if (name != null && name!.trim().isNotEmpty) return name;
    return null;
  }
}

/// The chosen place for the info row.
class NearestPlace {
  const NearestPlace({required this.name, required this.near});

  final String name;

  /// true: the click is "around" the place (`"NAME civarı"`); false: it is
  /// farther away (`"En yakın: NAME"`).
  final bool near;

  @override
  bool operator ==(Object other) =>
      other is NearestPlace && other.name == name && other.near == near;

  @override
  int get hashCode => Object.hash(name, near);
}

/// Largest distance (km) at which a place of [c] still counts as "around".
double nearThresholdKm(PlaceClass c) => switch (c) {
  PlaceClass.neighbourhood || PlaceClass.village || PlaceClass.town => 5,
  PlaceClass.city => 30,
  PlaceClass.state => 300,
  PlaceClass.country => 1500,
  PlaceClass.other => 5,
};

/// Picks the best place for [click]: the nearest named candidate; within 1 km
/// of each other the larger class wins (a city over its district).
/// Returns null when no candidate has a name.
NearestPlace? pickNearestPlace(
  GeoPoint click,
  List<PlaceCandidate> candidates, {
  required String languageCode,
}) {
  PlaceCandidate? best;
  String? bestName;
  var bestKm = double.infinity;
  for (final c in candidates) {
    final n = c.nameFor(languageCode);
    if (n == null) continue;
    final km = haversineKm(click, c.point);
    final closer = km < bestKm - 1;
    final tie = (km - bestKm).abs() <= 1;
    if (best == null ||
        closer ||
        (tie && c.placeClass.index < best.placeClass.index)) {
      best = c;
      bestName = n;
      bestKm = km;
    }
  }
  if (best == null) return null;
  return NearestPlace(
    name: bestName!,
    near: bestKm <= nearThresholdKm(best.placeClass),
  );
}
