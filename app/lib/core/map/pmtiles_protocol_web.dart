/// Registers the `pmtiles://` protocol with MapLibre GL JS (web only).
///
/// Follows "PMTiles on web" of the maplibre_gl 0.28.0 getting-started guide,
/// but pmtiles.js is NOT a `<script>` in web/index.html any more (A9.2: the
/// default OpenFreeMap path never needs it, and it came from a third-party
/// CDN on every page load). This fallback path (`MAP_SOURCE=pmtiles`) injects
/// the script itself, on demand; because the plugin loads MapLibre GL JS
/// itself, the registration runs from Dart after
/// `MapLibreMap.ensureWebLibraryLoaded()`. For a production fallback the file
/// must be served from our own origin (A10), see [_pmtilesScriptUrl].
@JS()
library;

import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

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

const String _pmtilesScriptUrl =
    'https://unpkg.com/pmtiles@4.4.0/dist/pmtiles.js';

bool _registered = false;
Future<void>? _scriptLoad;

/// Adds the pmtiles.js `<script>` once and completes when it has loaded.
Future<void> _loadScript() => _scriptLoad ??= () {
  final done = Completer<void>();
  final script = web.document.createElement('script') as web.HTMLScriptElement
    ..src = _pmtilesScriptUrl
    ..async = true;
  script.onload = ((web.Event _) => done.complete()).toJS;
  script.onerror = ((web.Event _) {
    _scriptLoad = null; // a later attempt may try again
    done.completeError(StateError('pmtiles.js could not be loaded'));
  }).toJS;
  web.document.head!.append(script);
  return done.future;
}();

/// Registers the protocol once and adds the archive at [archiveUrl]
/// (read with HTTP range requests).
Future<void> registerPmTilesProtocol(String archiveUrl) async {
  if (_registered) return;
  await _loadScript();
  if (_registered) return;
  _registered = true;
  final protocol = _Protocol();
  _addProtocol('pmtiles', protocol.tile);
  protocol.add(_PMTiles(_FetchSource(archiveUrl)));
}
