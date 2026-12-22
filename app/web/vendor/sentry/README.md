# Sentry JS SDK, self-hosted (A10.7)

On the web, sentry_flutter 10.6.0 sends every event through the Sentry JS SDK
(`JavascriptTransport`), and loads that SDK itself, at start-up, from
`https://browser.sentry-cdn.com/<version>/bundle.tracing.min.js` with a fixed
Subresource Integrity hash (`lib/src/web/sentry_js_bundle.dart`,
`sentry_js_sdk_version.dart`). The plugin has no option to change that
address, and the app's CSP (`script-src 'self'`) blocks the CDN: without the
JS SDK no event would leave the browser.

`<version>/sentry-self-host.js` (our code, loaded by `app/web/index.html`
before `flutter_bootstrap.js`) rewrites that one address, when the plugin sets
`<script>.src`, to the identical copy in this folder. The plugin still sets
its `integrity` attribute, so the browser checks that our copy is byte for
byte the file the plugin pins. Any other script address is untouched.

- Version: `11.14.0` = `sentryJsSdkVersion` of sentry_flutter 10.6.0.
- File: `bundle.tracing.min.js`, the plugin's production bundle, unchanged
  (downloaded from the CDN; its SHA-384 equals the plugin's
  `productionIntegrity`, `sha384-FEdt0/IxgNVJs3kxhbhfCl9LnCnyMvbP+swVOItiC5ta67Gukn3590Z5mkeJ2+H0`).
  The smaller tracing-free `bundle.min.js` cannot be used: the plugin's
  integrity hash only matches the tracing bundle (tracing stays off:
  `tracesSampleRate: 0`). Its `sourceMappingURL` comment only 404s in DevTools.
- `LICENSE.txt`: MIT, from npm `@sentry/browser@11.14.0`.
- Debug builds (`flutter run`) load the non-minified `bundle.tracing.js` from
  the CDN as before (no CSP there); only the production address is rewritten.
- Sentry off (no `SENTRY_DSN`): the plugin never adds the script; only the
  small shim loads.
- `SHA256SUMS`: checked by `tools/check_site.py`. `tools/tests/test_sentry_vendor.py`
  checks version, address and hash against the sentry_flutter in pubspec.lock.
- The folder name carries the version, so `/vendor/*` is cached for a year.

Upgrade (with every sentry_flutter upgrade):
1. Read `sentryJsSdkVersion` and `productionIntegrity` in the new
   sentry_flutter's `lib/src/web/sentry_js_sdk_version.dart`, and the
   production URL in `sentry_js_bundle.dart`.
2. Download that URL into a new `<v>/` folder; check
   `openssl dgst -sha384 -binary bundle.tracing.min.js | openssl base64 -A`
   equals the integrity. Copy `LICENSE` from `npm pack @sentry/browser@<v>`.
3. Copy `sentry-self-host.js` with the new version in both addresses, write
   `SHA256SUMS` (two spaces between hash and name), delete the old folder.
4. Update the script path in `app/web/index.html`.
