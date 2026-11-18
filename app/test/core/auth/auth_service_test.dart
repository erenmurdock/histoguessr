import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/auth/auth_error.dart';
import 'package:histoguessr/core/auth/auth_gateway.dart';
import 'package:histoguessr/core/auth/auth_service.dart';
import 'package:histoguessr/core/auth/login_intent_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../helpers/fake_auth_gateway.dart';

const _redirect = 'https://site.test/giris/donus';
final _cb = Uri.parse('$_redirect?code=abc');

void main() {
  group('Google', () {
    test('a guest is linked (same user id), not signed in anew', () async {
      final gw = FakeAuthGateway();
      final service = AuthService(gw);
      expect(service.googleIntent(), LoginIntent.link);
      await service.continueWithGoogle(_redirect);
      expect(gw.calls, ['startGoogleLink']);
      expect(gw.currentUserId, 'guest-user-0001');
    });

    test(
      'without a session or with a permanent account: normal sign-in',
      () async {
        for (final gw in [
          FakeAuthGateway(userId: null),
          FakeAuthGateway(anonymous: false, email: 'a@b.co'),
        ]) {
          final service = AuthService(gw);
          expect(service.googleIntent(), LoginIntent.signIn);
          await service.continueWithGoogle(_redirect);
          expect(gw.calls, ['startGoogleSignIn']);
        }
      },
    );

    test('"sign in instead" only signs in, never links', () async {
      final gw = FakeAuthGateway();
      await AuthService(gw).signInWithGoogleInstead(_redirect);
      expect(gw.calls, ['startGoogleSignIn']);
    });
  });

  group('e-mail link', () {
    test(
      'a guest gets the address added (same user id, link intent)',
      () async {
        final gw = FakeAuthGateway();
        final intent = await AuthService(gw).sendEmailLink('a@b.co', _redirect);
        expect(intent, LoginIntent.link);
        expect(gw.calls, ['updateEmail:a@b.co']);
      },
    );

    test('a guest with a taken address falls back to a sign-in link', () async {
      final gw = FakeAuthGateway()..registered.add('taken@b.co');
      final intent = await AuthService(gw)
          .sendEmailLink('taken@b.co', _redirect);
      expect(intent, LoginIntent.signIn);
      expect(gw.calls, ['updateEmail:taken@b.co', 'otp:taken@b.co:existing']);
    });

    test('no session / permanent account: normal one-time link', () async {
      final gw = FakeAuthGateway(userId: null);
      final intent = await AuthService(gw).sendEmailLink('a@b.co', _redirect);
      expect(intent, LoginIntent.signIn);
      expect(gw.calls, ['otp:a@b.co:create']);
    });

    test('429 and other failures become AuthError without raw text', () async {
      final gw = FakeAuthGateway()
        ..failures['updateEmail'] = sb.AuthException(
          'SECRET detail',
          statusCode: '429',
          code: 'over_email_send_rate_limit',
        );
      await expectLater(
        AuthService(gw).sendEmailLink('a@b.co', _redirect),
        throwsA(
          isA<AuthError>().having(
            (e) => e.kind,
            'kind',
            AuthErrorKind.rateLimited,
          ),
        ),
      );
    });

    test('429 on the fallback link is a rate limit too', () async {
      final gw = FakeAuthGateway()
        ..registered.add('t@b.co')
        ..failures['sendEmailOtp'] = sb.AuthException(
          'x',
          statusCode: '429',
          code: 'over_email_send_rate_limit',
        );
      await expectLater(
        AuthService(gw).sendEmailLink('t@b.co', _redirect),
        throwsA(
          isA<AuthError>().having(
            (e) => e.kind,
            'kind',
            AuthErrorKind.rateLimited,
          ),
        ),
      );
    });
  });

  group('callback', () {
    final converted = const AuthSnapshot(
      userId: 'guest-user-0001',
      isAnonymous: false,
      email: 'a@b.co',
    );

    test('guest conversion keeps the id, refreshes, signs out others once (S4, S12, S13)', () async {
      final gw = FakeAuthGateway()..afterExchange = converted;
      await AuthService(gw).completeCallback(_cb, LoginIntent.link);
      expect(gw.calls, ['exchange', 'refresh', 'signOut:others']);
      expect(gw.currentUserId, 'guest-user-0001');
      expect(gw.isAnonymous, isFalse);
      expect(gw.count('signOut:others'), 1);
    });

    test('a normal sign-in does not touch other sessions', () async {
      final gw = FakeAuthGateway()
        ..afterExchange = const AuthSnapshot(
          userId: 'perm-1',
          isAnonymous: false,
        );
      await AuthService(gw).completeCallback(_cb, LoginIntent.signIn);
      expect(gw.calls, ['exchange']);
    });

    test('a failed exchange (conflict) throws and signs nobody out', () async {
      final gw = FakeAuthGateway()
        ..failures['exchange'] = sb.AuthException(
          'Identity is already linked to another user',
          statusCode: 'identity_already_exists',
          code: 'server_error',
        );
      await expectLater(
        AuthService(gw).completeCallback(_cb, LoginIntent.link),
        throwsA(
          isA<AuthError>().having(
            (e) => e.kind,
            'kind',
            AuthErrorKind.identityConflict,
          ),
        ),
      );
      expect(gw.calls, ['exchange']);
      expect(gw.currentUserId, 'guest-user-0001');
    });

    test(
      'refresh or sign-out-others failing does not fail the login',
      () async {
        final gw = FakeAuthGateway()
          ..afterExchange = converted
          ..failures['refresh'] = StateError('x')
          ..failures['signOut'] = StateError('y');
        await AuthService(gw).completeCallback(_cb, LoginIntent.link);
        expect(gw.calls, ['exchange', 'refresh', 'signOut:others']);
        expect(gw.isAnonymous, isFalse);
      },
    );
  });

  group('sign-out', () {
    test('signs out and starts a fresh guest session (S9)', () async {
      final gw = FakeAuthGateway(anonymous: false, email: 'a@b.co');
      await AuthService(gw).signOutToGuest();
      expect(gw.calls, ['signOut', 'signInAnonymously']);
      expect(gw.isAnonymous, isTrue);
      expect(gw.currentUserId, 'new-guest-0002');
    });
  });
}
