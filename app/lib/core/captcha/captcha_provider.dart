import 'package:flutter/foundation.dart';

/// Why a CAPTCHA token could not be obtained. Carries no raw message and
/// never a token (A7.1b, C4).
enum CaptchaFailure { scriptLoad, timeout, failed, expired, unsupported }

class CaptchaException implements Exception {
  const CaptchaException(this.kind);

  final CaptchaFailure kind;

  @override
  String toString() => 'CaptchaException(${kind.name})';
}

/// Source of one-time CAPTCHA tokens (Cloudflare Turnstile on the web).
///
/// A token is single use and short lived: call [getToken] right before every
/// protected request and never keep or reuse the result.
abstract class CaptchaProvider {
  /// A fresh token, or null when CAPTCHA is switched off (no site key, local
  /// development against a Supabase project that does not require it).
  /// Throws [CaptchaException] when the check could not be completed.
  Future<String?> getToken({required String action});
}

/// CAPTCHA off: protected calls go out without a token.
class DisabledCaptcha implements CaptchaProvider {
  const DisabledCaptcha();

  @override
  Future<String?> getToken({required String action}) async => null;
}

/// What the widget layer shares with the captcha implementation: the app
/// language and the card title for Turnstile, and whether the visible
/// challenge box is currently shown (for the screen-reader announcement).
class CaptchaUi {
  /// `tr` or `en`; updated by the root announcer from the app locale.
  String language = 'tr';

  /// Localized title shown above the challenge box.
  String challengeTitle = '';

  /// True while Turnstile asks the user to interact.
  final ValueNotifier<bool> challengeVisible = ValueNotifier<bool>(false);
}
