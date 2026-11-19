import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/captcha/captcha_config.dart';
import 'package:histoguessr/core/config/supabase_config.dart';

void main() {
  test('no key: off in debug, a configuration error in release', () {
    expect(
      CaptchaConfig.resolve(siteKey: '', isRelease: false).enabled,
      isFalse,
    );
    expect(
      CaptchaConfig.resolve(siteKey: '  ', isRelease: false).enabled,
      isFalse,
    );
    expect(
      () => CaptchaConfig.resolve(siteKey: '', isRelease: true),
      throwsA(
        isA<SupabaseConfigException>().having(
          (e) => e.message,
          'message',
          contains('TURNSTILE_SITE_KEY'),
        ),
      ),
    );
  });

  test('site keys are accepted (test key and real-looking formats)', () {
    for (final key in [
      '1x00000000000000000000AA',
      '2x00000000000000000000AB',
      '3x00000000000000000000FF',
      '0x4AAAAAAAAbcdefghijklmn',
      '0x4AAAAAAAAbcdefghijklmnopqrstu', // 31 chars: below the limit
      'anything-else-1234',
    ]) {
      final c = CaptchaConfig.resolve(siteKey: key, isRelease: true);
      expect(c.enabled, isTrue, reason: key);
      expect(c.siteKey, key);
    }
  });

  test('plainly secret keys are refused, without echoing the value', () {
    for (final key in [
      '1x0000000000000000000000000000000AA',
      '2x0000000000000000000000000000000AA',
      '3x0000000000000000000000000000000AA',
      '0x4AAAAAAAAbcdefghijklmnopqrstuvwx', // 34
      '0x4AAAAAAAAbcdefghijklmnopqrstuvwxyzABCDEF',
    ]) {
      for (final release in [true, false]) {
        expect(
          () => CaptchaConfig.resolve(siteKey: key, isRelease: release),
          throwsA(
            isA<ForbiddenKeyException>().having(
              (e) => e.toString().contains(key),
              'leaks the key',
              isFalse,
            ),
          ),
          reason: key,
        );
      }
    }
  });
}
