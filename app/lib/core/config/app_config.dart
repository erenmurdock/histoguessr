/// Public (non-secret) settings of the web app.
abstract final class AppConfig {
  /// `--dart-define=APP_PUBLIC_URL=https://example.com` (shown on the share
  /// card and in the share text). Empty = the plain brand name is used.
  static const String publicUrlEnv = String.fromEnvironment('APP_PUBLIC_URL');

  static const String fallbackSiteName = 'histoguessr';

  /// Name shown to people: the host of [publicUrlEnv].
  static String get siteName => siteNameFrom(publicUrlEnv);

  /// "https://www.example.com/path/" -> "www.example.com"; blank or
  /// unparsable -> [fallbackSiteName].
  static String siteNameFrom(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return fallbackSiteName;
    final withScheme = trimmed.contains('://') ? trimmed : 'https://$trimmed';
    final uri = Uri.tryParse(withScheme);
    final host = uri?.host ?? '';
    return host.isEmpty ? fallbackSiteName : host;
  }
}
