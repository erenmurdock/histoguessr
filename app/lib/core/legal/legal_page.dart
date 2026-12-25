/// The static legal pages (A9.3, `landing/`). They are served by the site
/// (Cloudflare Pages), not by the Flutter router, so they are opened as real
/// pages in a new tab and never through go_router.
enum LegalPage {
  terms('/kosullar'),
  privacy('/gizlilik'),
  kvkk('/kvkk'),

  /// Sources of the photos shown outside the game (A12.4b).
  photos('/kaynaklar#ana-sayfa');

  const LegalPage(this.path);

  final String path;

  /// Absolute address on the same origin as the running app.
  Uri uri([Uri? base]) => (base ?? Uri.base).resolve(path);
}
