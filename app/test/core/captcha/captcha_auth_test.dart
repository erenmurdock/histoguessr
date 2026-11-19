import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/auth/auth_error.dart';
import 'package:histoguessr/core/auth/auth_gateway.dart';
import 'package:histoguessr/core/auth/auth_service.dart';
import 'package:histoguessr/core/captcha/captcha_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../helpers/fake_auth_gateway.dart';
import '../../helpers/fake_captcha_provider.dart';

const _redirect = 'https://site.test/giris/donus';

void main() {
  group('first visit (ensureSession)', () {
    test('token first, then the anonymous sign-in carries it', () async {
      final gw = FakeAuthGateway(userId: null);
      final captcha = FakeCaptchaProvider();
      await ensureSession(gw, captcha: captcha);
      expect(captcha.actions, ['anonymous_signin']);
      expect(gw.anonymousTokens, ['t1']);
    });

    test('token failure: no sign-in is attempted', () async {
      final gw = FakeAuthGateway(userId: null);
      final captcha = FakeCaptchaProvider(
        failure: const CaptchaException(CaptchaFailure.scriptLoad),
      );
      await expectLater(
        ensureSession(gw, captcha: captcha),
        throwsA(isA<AuthFailure>()),
      );
      expect(gw.calls, isEmpty);
    });

    test('an existing session asks for no token', () async {
      final gw = FakeAuthGateway();
      final captcha = FakeCaptchaProvider();
      await ensureSession(gw, captcha: captcha);
      expect(captcha.actions, isEmpty);
      expect(gw.calls, isEmpty);
    });

    test('retry fetches a NEW token (never the same one twice)', () async {
      final gw = FakeAuthGateway(userId: null)
        ..failures['signInAnonymously'] = sb.AuthException(
          'x',
          statusCode: '429',
          code: 'over_request_rate_limit',
        );
      final captcha = FakeCaptchaProvider();
      await expectLater(
        ensureSession(gw, captcha: captcha),
        throwsA(isA<AuthFailure>()),
      );
      gw.failures.clear();
      await ensureSession(gw, captcha: captcha);
      expect(gw.anonymousTokens, ['t1', 't2']);
    });

    test('CAPTCHA off: sign-in goes out without a token', () async {
      final gw = FakeAuthGateway(userId: null);
      await ensureSession(gw);
      expect(gw.anonymousTokens, [null]);
    });
  });

  group('e-mail link', () {
    test('every OTP call has its own fresh token', () async {
      final captcha = FakeCaptchaProvider();
      // Guest + address already registered: updateEmail fails, OTP follows.
      final gw = FakeAuthGateway()..registered.add('a@b.co');
      await AuthService(gw, captcha).sendEmailLink('a@b.co', _redirect);
      final gw2 = FakeAuthGateway(anonymous: false, email: 'x@y.co');
      await AuthService(gw2, captcha).sendEmailLink('c@d.co', _redirect);
      expect(gw.otpTokens, ['t1']);
      expect(gw2.otpTokens, ['t2']);
      expect(captcha.issued.toSet().length, captcha.issued.length);
    });

    test('a plain guest e-mail change needs no token (updateUser)', () async {
      final captcha = FakeCaptchaProvider();
      final gw = FakeAuthGateway();
      await AuthService(gw, captcha).sendEmailLink('a@b.co', _redirect);
      expect(captcha.actions, isEmpty);
      expect(gw.otpTokens, isEmpty);
    });

    test('no token: nothing is sent, error maps to captcha', () async {
      final gw = FakeAuthGateway(anonymous: false, email: 'x@y.co');
      final captcha = FakeCaptchaProvider(
        failure: const CaptchaException(CaptchaFailure.timeout),
      );
      await expectLater(
        AuthService(gw, captcha).sendEmailLink('a@b.co', _redirect),
        throwsA(
          isA<AuthError>().having((e) => e.kind, 'kind', AuthErrorKind.captcha),
        ),
      );
      expect(gw.calls, isEmpty);
    });
  });

  test('Google never asks for a token', () async {
    final captcha = FakeCaptchaProvider();
    for (final gw in [
      FakeAuthGateway(),
      FakeAuthGateway(anonymous: false, email: 'a@b.co'),
    ]) {
      final s = AuthService(gw, captcha);
      await s.continueWithGoogle(_redirect);
      await s.signInWithGoogleInstead(_redirect);
    }
    expect(captcha.actions, isEmpty);
  });

  test('sign-out to guest gets a fresh token', () async {
    final captcha = FakeCaptchaProvider();
    final gw = FakeAuthGateway(anonymous: false, email: 'a@b.co');
    await AuthService(gw, captcha).signOutToGuest();
    expect(gw.anonymousTokens, ['t1']);
  });

  group('error mapping', () {
    AuthErrorKind kindOf(Object e) => AuthError.from(e).kind;

    test('captcha_failed and CaptchaException map to captcha', () {
      expect(
        kindOf(sb.AuthException('x', code: 'captcha_failed')),
        AuthErrorKind.captcha,
      );
      expect(
        kindOf(const CaptchaException(CaptchaFailure.failed)),
        AuthErrorKind.captcha,
      );
      expect(
        kindOf(AuthFailure(const CaptchaException(CaptchaFailure.scriptLoad))),
        AuthErrorKind.captcha,
      );
    });

    test('no token or raw detail in toString', () {
      const e = CaptchaException(CaptchaFailure.expired);
      expect(e.toString(), 'CaptchaException(expired)');
    });
  });
}
