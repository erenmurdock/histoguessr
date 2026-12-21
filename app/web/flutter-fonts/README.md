# Flutter engine fallback font (A10.7)

The Flutter web engine always downloads Roboto at start-up when the app has no
`Roboto` font family, from `fontFallbackBaseUrl` + `roboto/v32/KFOmCnqEu92Fr1Me4GZLCzYlKw.woff2`.
`web/flutter_bootstrap.js` points that base here (`/flutter-fonts/`) instead of
`https://fonts.gstatic.com/s/`, so the app makes no request to Google.

- `roboto/v32/KFOmCnqEu92Fr1Me4GZLCzYlKw.woff2`: downloaded once, byte for byte,
  from `https://fonts.gstatic.com/s/roboto/v32/KFOmCnqEu92Fr1Me4GZLCzYlKw.woff2`
  (the path is fixed in the engine, `canvaskit/fonts.dart`). Roboto 2.137,
  Apache License 2.0 (the font's own name table says so): `LICENSE-Roboto.txt`.
- `SHA256SUMS`: checked by `tools/tests` and `tools/check_site.py`.

Only Roboto is here. Glyphs that neither the app fonts (Inter, Fraunces, Lucide)
nor Roboto cover (e.g. CJK or Arabic place names) render as boxes: the engine
tries `<base>notosans…` files, gets 404s and gives up for the session.

If a Flutter upgrade changes the Roboto path (`v32`), copy the new file to the
new path, update `SHA256SUMS` and the test constant in `tools/check_site.py`.
