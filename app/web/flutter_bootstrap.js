{{flutter_js}}
{{flutter_build_config}}

// A10.7: every engine resource comes from our own origin.
// * CanvasKit: `flutter build web --no-web-resources-cdn` (tools/build_site.ps1)
//   makes the loader use ./canvaskit/ instead of www.gstatic.com.
// * Fallback fonts: the engine downloads Roboto at start-up (and fonts for
//   glyphs the app fonts lack) from fontFallbackBaseUrl, by default
//   https://fonts.gstatic.com/s/. Ours serves only Roboto (flutter-fonts/);
//   other scripts have no fallback. ABSOLUTE path: the app also runs under
//   /oyun/<id>, where a relative one would resolve below that route.
// * No serviceWorkerSettings: Flutter's service worker is deprecated (the
//   generated flutter_service_worker.js only unregisters itself) and this site
//   was never served with one, so there is nothing to clean up.
_flutter.loader.load({
  config: {
    fontFallbackBaseUrl: "/flutter-fonts/",
  },
});
