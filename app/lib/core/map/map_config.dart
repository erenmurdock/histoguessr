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

/// MapLibre GL JS build served from our own origin (A10.7): no CDN, so the
/// app's Content-Security-Policy needs no third-party script host. The
/// version must equal the build maplibre_gl_web pins (`kMapLibreJsVersion`,
/// 6.16.0 for maplibre_gl 0.28.0): its JS interop is written against it.
/// Files: `web/vendor/maplibre-gl/<version>/` (see the README there); the
/// versioned folder is what makes the long cache lifetime in `_headers` safe.
const String mapLibreVendorVersion = '6.16.0';

/// Absolute paths (the app also runs under `/oyun/<id>`, where a relative
/// path would resolve below that route).
const String mapLibreVendorDir = '/vendor/maplibre-gl/$mapLibreVendorVersion';

/// ES module build: the only one MapLibre GL JS 6 ships. Its worker
/// (`maplibre-gl-worker.mjs`) is resolved next to it, same origin.
const String mapLibreVendorScriptUrl = '$mapLibreVendorDir/maplibre-gl.mjs';

const String mapLibreVendorStyleUrl = '$mapLibreVendorDir/maplibre-gl.css';
