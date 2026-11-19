import '../config/supabase_config.dart';

/// Turnstile settings from `--dart-define=TURNSTILE_SITE_KEY=...` (the site
/// key is public). The secret key must never reach the client.
class CaptchaConfig {
  const CaptchaConfig._(this.siteKey);

  static const String siteKeyEnvName = 'TURNSTILE_SITE_KEY';

  /// No key: CAPTCHA off (debug only).
  static const CaptchaConfig disabled = CaptchaConfig._(null);

  /// Null when CAPTCHA is off.
  final String? siteKey;

  bool get enabled => siteKey != null;

  /// Cloudflare's documented always-pass/always-fail SECRET test values.
  static const Set<String> _knownSecrets = {
    '1x0000000000000000000000000000000AA',
    '2x0000000000000000000000000000000AA',
    '3x0000000000000000000000000000000AA',
  };

  /// Site keys are about 24 characters, secrets 35+.
  static const int _secretMinLength = 32;

  factory CaptchaConfig.fromEnvironment({required bool isRelease}) =>
      CaptchaConfig.resolve(
        siteKey: const String.fromEnvironment(siteKeyEnvName),
        isRelease: isRelease,
      );

  /// Pure rules. Empty key: off in debug, a configuration error in release.
  /// Only keys that are plainly secret are refused (known test secrets, or
  /// 32+ characters); anything else counts as a site key, so a future change
  /// of the key format cannot lock out a real key.
  factory CaptchaConfig.resolve({
    required String siteKey,
    required bool isRelease,
  }) {
    final key = siteKey.trim();
    if (key.isEmpty) {
      if (isRelease) {
        throw const SupabaseConfigException(
          '$siteKeyEnvName tanımlı değil. Yayın derlemesi için Turnstile site '
          'anahtarı gerekir (--dart-define-from-file=config/...).',
        );
      }
      return disabled;
    }
    if (isSecretLooking(key)) {
      throw const ForbiddenKeyException(
        '$siteKeyEnvName bir GİZLİ anahtara benziyor. Gizli anahtar istemciye '
        'girmemeli; yalnızca herkese açık site anahtarını kullanın.',
      );
    }
    return CaptchaConfig._(key);
  }

  static bool isSecretLooking(String key) =>
      key.length >= _secretMinLength || _knownSecrets.contains(key);
}
