# MapLibre GL JS, self-hosted (A10.7)

The map plugin (maplibre_gl 0.28.0) would import MapLibre GL JS from unpkg.com.
`lib/core/map/maplibre_guess_map.dart` sets `MapLibreMap.webLibrarySource` to
the copy here instead (`map_config.dart`: `mapLibreVendorScriptUrl`).

- Version: `6.16.0` = `kMapLibreJsVersion` of maplibre_gl_web 0.28.0 (the
  plugin's JS interop is written against exactly that build;
  `test/core/map/maplibre_web_source_test.dart` checks they match).
- Source: npm `maplibre-gl@6.16.0`
  (`https://registry.npmjs.org/maplibre-gl/-/maplibre-gl-6.16.0.tgz`, integrity
  `sha512-gApO66EMtoDZuio680RUBvskR7ahFd/NNhLN4tBAs+Y7FeT4gQV8zVFgYVMRmFxQznOEzecW19w6xOd9XjZjiA==`),
  files copied unchanged from `package/dist/` (+ `package/LICENSE.txt`, BSD-3-Clause).
- `maplibre-gl.mjs` loads its worker `maplibre-gl-worker.mjs` from the same
  folder (same origin, so a plain module worker: `worker-src 'self'`, no blob).
  `maplibre-gl-shared.mjs` in the package is empty and not needed. Source maps
  are not shipped (the `sourceMappingURL` comments only 404 in DevTools).
- `SHA256SUMS`: checked by `tools/tests` and `tools/check_site.py`.
- `.mjs` must be served as JavaScript (`landing/_headers` sets it).
- The folder name carries the version, so `/vendor/*` is cached for a year.

Upgrade (only together with a maplibre_gl upgrade):
1. `npm pack maplibre-gl@<v>` in a scratch folder, compare the integrity with
   `npm view maplibre-gl@<v> dist.integrity`.
2. Copy `dist/maplibre-gl.mjs`, `dist/maplibre-gl-worker.mjs`,
   `dist/maplibre-gl.css`, `LICENSE.txt` into a new `<v>/` folder, write
   `SHA256SUMS` (`sha256sum … > SHA256SUMS`), delete the old folder.
3. Update `mapLibreVendorVersion` in `lib/core/map/map_config.dart`.
