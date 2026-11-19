import 'captcha_provider.dart';

/// Non-web build: Turnstile needs a browser.
CaptchaProvider createTurnstileCaptcha(String siteKey, CaptchaUi ui) =>
    const _UnsupportedCaptcha();

class _UnsupportedCaptcha implements CaptchaProvider {
  const _UnsupportedCaptcha();

  @override
  Future<String?> getToken({required String action}) =>
      Future<String?>.error(const CaptchaException(CaptchaFailure.unsupported));
}
