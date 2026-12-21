import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/map/map_config.dart';
import 'package:histoguessr/core/map/maplibre_guess_map.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

/// A10.7: MapLibre GL JS comes from our own origin, never the plugin's CDN.
void main() {
  test('the vendored build is the ES module under an absolute, versioned '
      'path', () {
    expect(mapLibreVendorVersion, matches(RegExp(r'^\d+\.\d+\.\d+$')));
    expect(
      mapLibreVendorScriptUrl,
      '/vendor/maplibre-gl/$mapLibreVendorVersion/maplibre-gl.mjs',
    );
    expect(
      mapLibreVendorStyleUrl,
      '/vendor/maplibre-gl/$mapLibreVendorVersion/maplibre-gl.css',
    );
  });

  test('configureMapLibreWebSource points the plugin at the vendored copy', () {
    final previous = MapLibreMap.webLibrarySource;
    addTearDown(() => MapLibreMap.webLibrarySource = previous);

    configureMapLibreWebSource();
    configureMapLibreWebSource(); // idempotent

    final source = MapLibreMap.webLibrarySource!;
    expect(source.preloaded, isFalse);
    expect(source.scriptUrl, mapLibreVendorScriptUrl);
    expect(source.styleUrl, mapLibreVendorStyleUrl);
    expect(source.scriptUrl, isNot(contains('://')));
  });

  test('the files the source points at are shipped in web/', () {
    for (final url in [mapLibreVendorScriptUrl, mapLibreVendorStyleUrl]) {
      expect(File('web$url').existsSync(), isTrue, reason: url);
    }
    // The worker is resolved next to the module (same origin, no blob:).
    expect(
      File('web$mapLibreVendorDir/maplibre-gl-worker.mjs').existsSync(),
      isTrue,
    );
  });

  test('the vendored version is the one maplibre_gl_web pins', () {
    // pubspec.lock pins maplibre_gl_web; its js_loader names the JS build.
    final lines = File('pubspec.lock').readAsLinesSync();
    final start = lines.indexWhere((l) => l.trim() == 'maplibre_gl_web:');
    expect(start, isNot(-1));
    final versionLine = lines
        .skip(start + 1)
        .firstWhere((l) => l.trim().startsWith('version:'));
    final plugin = RegExp(r'"([^"]+)"').firstMatch(versionLine);
    expect(plugin, isNotNull);
    final cache =
        Platform.environment['PUB_CACHE'] ??
        (Platform.isWindows
            ? '${Platform.environment['LOCALAPPDATA']}\\Pub\\Cache'
            : '${Platform.environment['HOME']}/.pub-cache');
    final loader = File(
      '$cache/hosted/pub.dev/maplibre_gl_web-${plugin!.group(1)}'
      '/lib/src/js_loader.dart',
    );
    if (!loader.existsSync()) {
      markTestSkipped('pub cache not found: ${loader.path}');
      return;
    }
    final pinned = RegExp(r"kMapLibreJsVersion = '([^']+)'")
        .firstMatch(loader.readAsStringSync());
    expect(pinned?.group(1), mapLibreVendorVersion);
  });
}
