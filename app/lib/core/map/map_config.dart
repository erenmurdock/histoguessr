// Map configuration, given at build time (never hard-coded).

/// Which map path the trial page uses. One setting decides:
/// `--dart-define=MAP_SOURCE=openfreemap` (default) or `=pmtiles`.
enum MapSource { openfreemap, pmtiles }

const String _mapSourceName = String.fromEnvironment(
  'MAP_SOURCE',
  defaultValue: 'openfreemap',
);

/// OpenFreeMap style address (e.g. the public "Liberty" style); never
/// hard-coded: `--dart-define=MAP_STYLE_URL=...`.
const String mapStyleUrl = String.fromEnvironment('MAP_STYLE_URL');

/// Own PMTiles archive (fallback path): `--dart-define=MAP_PMTILES_URL=...`.
const String mapPmtilesUrl = String.fromEnvironment('MAP_PMTILES_URL');

/// Resolved source; throws a readable [StateError] for an unknown value.
MapSource resolveMapSource([String name = _mapSourceName]) {
  for (final s in MapSource.values) {
    if (s.name == name) return s;
  }
  throw StateError(
    'MAP_SOURCE="$name" is not valid. Use "openfreemap" (default) or '
    '"pmtiles".',
  );
}
