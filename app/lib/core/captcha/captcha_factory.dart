import 'captcha_config.dart';
import 'captcha_provider.dart';
import 'turnstile_captcha_stub.dart'
    if (dart.library.js_interop) 'turnstile_captcha_web.dart';

/// The provider for [config]: Turnstile when a site key is set, else off.
CaptchaProvider buildCaptchaProvider(CaptchaConfig config, CaptchaUi ui) {
  final key = config.siteKey;
  return key == null
      ? const DisabledCaptcha()
      : createTurnstileCaptcha(key, ui);
}
