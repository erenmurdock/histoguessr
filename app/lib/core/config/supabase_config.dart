import 'dart:convert';

/// Thrown when SUPABASE_URL / SUPABASE_PUBLISHABLE_KEY are missing or malformed.
class SupabaseConfigException implements Exception {
  const SupabaseConfigException(this.message);

  final String message;

  @override
  String toString() => 'SupabaseConfigException: $message';
}

/// Thrown when the configured key is a secret one. The key value is never
/// put in the message.
class ForbiddenKeyException extends SupabaseConfigException {
  const ForbiddenKeyException(super.message);

  @override
  String toString() => 'ForbiddenKeyException: $message';
}

/// Supabase connection settings, read from `--dart-define` (never hard-coded).
class SupabaseConfig {
  const SupabaseConfig._(this.url, this.publishableKey);

  static const String urlEnvName = 'SUPABASE_URL';
  static const String keyEnvName = 'SUPABASE_PUBLISHABLE_KEY';

  static const String _help =
      'Uygulamayı --dart-define-from-file=config/dev.local.json ile '
      '($urlEnvName ve $keyEnvName) çalıştırın.';

  final String url;
  final String publishableKey;

  factory SupabaseConfig.fromEnvironment() => SupabaseConfig.validate(
    const String.fromEnvironment(urlEnvName),
    const String.fromEnvironment(keyEnvName),
  );

  /// Pure validation. Rejects missing values, a malformed URL and any key
  /// that is a secret one (`sb_secret_` or a JWT with role service_role).
  factory SupabaseConfig.validate(String rawUrl, String rawKey) {
    final url = rawUrl.trim();
    final key = rawKey.trim();
    if (url.isEmpty) {
      throw const SupabaseConfigException('$urlEnvName tanımlı değil. $_help');
    }
    if (key.isEmpty) {
      throw const SupabaseConfigException('$keyEnvName tanımlı değil. $_help');
    }
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty) {
      throw const SupabaseConfigException(
        '$urlEnvName geçersiz: http(s) adresi bekleniyor. $_help',
      );
    }
    if (isSecretKey(key)) {
      throw const ForbiddenKeyException(
        '$keyEnvName bir GİZLİ anahtar (secret / service_role). Gizli anahtar '
        'istemciye girmemeli; yalnızca publishable anahtarı kullanın.',
      );
    }
    return SupabaseConfig._(url.replaceAll(RegExp(r'/+$'), ''), key);
  }

  /// True for `sb_secret_...` keys and JWTs whose role claim is service_role.
  static bool isSecretKey(String key) {
    if (key.startsWith('sb_secret_')) return true;
    final parts = key.split('.');
    if (parts.length != 3) return false;
    try {
      final payload = utf8.decode(
        base64Url.decode(base64Url.normalize(parts[1])),
      );
      final json = jsonDecode(payload);
      return json is Map && json['role'] == 'service_role';
    } on Object {
      return false;
    }
  }
}
