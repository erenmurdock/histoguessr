/// Registers the `pmtiles://` protocol with MapLibre GL JS (web only).
///
/// Follows "PMTiles on web" of the maplibre_gl 0.28.0 getting-started guide:
/// pmtiles.js is a plain `<script>` in web/index.html; because the plugin
/// loads MapLibre GL JS itself, the registration runs from Dart after
/// `MapLibreMap.ensureWebLibraryLoaded()`.
@JS()
library;

import 'dart:js_interop';

@JS('maplibregl.addProtocol')
external void _addProtocol(String customProtocol, JSFunction loadFn);

@JS('pmtiles.Protocol')
extension type _Protocol._(JSObject _) implements JSObject {
  external _Protocol();

  external JSFunction get tile;

  external void add(_PMTiles archive);
}

@JS('pmtiles.PMTiles')
extension type _PMTiles._(JSObject _) implements JSObject {
  external _PMTiles(_FetchSource source);
}

@JS('pmtiles.FetchSource')
extension type _FetchSource._(JSObject _) implements JSObject {
  external _FetchSource(String url);
}

bool _registered = false;

/// Registers the protocol once and adds the archive at [archiveUrl]
/// (read with HTTP range requests).
void registerPmTilesProtocol(String archiveUrl) {
  if (_registered) return;
  _registered = true;
  final protocol = _Protocol();
  _addProtocol('pmtiles', protocol.tile);
  protocol.add(_PMTiles(_FetchSource(archiveUrl)));
}
