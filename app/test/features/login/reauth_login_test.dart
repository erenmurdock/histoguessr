import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/app/app_router.dart';
import 'package:histoguessr/core/auth/auth_gateway.dart';
import 'package:histoguessr/core/auth/login_intent_storage.dart';
import 'package:histoguessr/core/auth/return_path.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_auth_gateway.dart';
import 'login_test_env.dart';

FakeAuthGateway permanentGateway({String? email = 'eren@example.com'}) =>
    FakeAuthGateway(userId: 'perm-user-0001', anonymous: false, email: email);

const _reauthLocation = '/giris?donus=%2Fprofil&dogrula=1';

List<String> mergeCalls(LoginEnv env) => [
  for (final c in env.api.calls)
    if (c == 'countOwnGames' || c.contains('MergeTicket')) c,
];

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('re-authentication mode (dogrula=1)', () {
    testWidgets('a permanent account sees the form instead of being sent on', (
      tester,
    ) async {
      final env = LoginEnv(
        gateway: permanentGateway(),
        initialLocation: _reauthLocation,
      );
      await env.open(tester);
      expect(env.path, '/giris');
      expect(find.text('Güvenlik için tekrar giriş yap'), findsOneWidget);
      expect(find.text('Google ile devam et'), findsOneWidget);
      expect(find.text('Giriş kodu gönder'), findsOneWidget);
      expect(find.text('Zaten giriş yaptın.'), findsNothing);
    });

    testWidgets('the e-mail is the account\'s own and cannot be edited', (
      tester,
    ) async {
      final env = LoginEnv(
        gateway: permanentGateway(),
        initialLocation: _reauthLocation,
      );
      await env.open(tester);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.enabled, isFalse);
      expect(field.controller!.text, 'eren@example.com');
    });

    testWidgets(
      'no guest button, no guest note; Close goes back to the profile',
      (tester) async {
        final env = LoginEnv(
          gateway: permanentGateway(),
          initialLocation: _reauthLocation,
        );
        await env.open(tester);
        expect(find.text('Misafir olarak devam et'), findsNothing);
        expect(find.textContaining('misafir oyunların'), findsNothing);
        await tester.tap(find.text('Kapat'));
        await env.settle(tester);
        expect(env.path, '/profil');
      },
    );

    testWidgets(
      'Google: a plain sign-in (never a link), intent and return stored',
      (tester) async {
        final gw = permanentGateway();
        final env = LoginEnv(gateway: gw, initialLocation: _reauthLocation);
        await env.open(tester);
        await tester.tap(find.text('Google ile devam et'));
        await env.settle(tester);
        expect(gw.calls, ['startGoogleSignIn']);
        final stored = await takeIntent();
        expect(stored.intent, LoginIntent.signIn);
        expect(stored.returnTo, '/profil');
        expect(mergeCalls(env), isEmpty);
      },
    );

    testWidgets('e-mail: sent to the own address only, no user is created', (
      tester,
    ) async {
      final gw = permanentGateway();
      final env = LoginEnv(gateway: gw, initialLocation: _reauthLocation);
      await env.open(tester);
      await tester.tap(find.text('Giriş kodu gönder'));
      await env.settle(tester);
      expect(gw.calls, ['otp:eren@example.com:existing']);
      expect(find.text('Kod gönderildi'), findsOneWidget);
      expect(find.text('Farklı bir adres kullan'), findsNothing);
      expect(find.text('Geri dön'), findsOneWidget);
      final stored = await takeIntent();
      expect(stored.intent, LoginIntent.signIn);
      expect(stored.returnTo, '/profil');
      expect(mergeCalls(env), isEmpty);
    });

    testWidgets(
      'a Google-only account (no e-mail) gets the Google button only',
      (tester) async {
        final env = LoginEnv(
          gateway: permanentGateway(email: null),
          initialLocation: _reauthLocation,
        );
        await env.open(tester);
        expect(find.text('Google ile devam et'), findsOneWidget);
        expect(find.byType(TextField), findsNothing);
        expect(find.text('Giriş kodu gönder'), findsNothing);
      },
    );

    testWidgets('a guest with dogrula=1 gets the normal login', (tester) async {
      final env = LoginEnv(initialLocation: _reauthLocation);
      await env.open(tester);
      expect(find.text('Skorunu kaydet'), findsOneWidget);
      expect(find.text('Misafir olarak devam et'), findsOneWidget);
    });

    testWidgets('coming back signs in as usual and returns to the profile', (
      tester,
    ) async {
      final gw = permanentGateway()
        ..afterExchange = const AuthSnapshot(
          userId: 'perm-user-0001',
          isAnonymous: false,
          email: 'eren@example.com',
        );
      final env = LoginEnv(
        gateway: gw,
        initialLocation: '/giris/donus?code=SECRET-CODE',
        callback: Uri.parse('https://site.test/giris/donus?code=SECRET-CODE'),
      );
      await const LoginIntentStorage().save(
        const LoginIntentRecord(
          intent: LoginIntent.signIn,
          returnTo: '/profil',
        ),
      );
      await env.open(tester);
      expect(env.path, '/profil');
      expect(env.uri.hasQuery, isFalse);
      // No transfer in a permanent -> permanent sign-in.
      expect(mergeCalls(env), isEmpty);
      expect(gw.calls, ['exchange']);
    });
  });

  group('without a valid dogrula the old behaviour stays', () {
    testWidgets('a permanent account is sent straight back', (tester) async {
      final env = LoginEnv(
        gateway: permanentGateway(),
        initialLocation: '/giris?donus=%2Fprofil',
      );
      await env.open(tester);
      expect(env.path, '/profil');
    });

    for (final bad in [
      'dogrula=0',
      'dogrula=true',
      'dogrula=1x',
      // (`dogrula=%31` is decoded to `1` by the router before the page sees it.)
      'dogrula=1&dogrula=1',
      'dogrula=1&dogrula=0',
      'dogrula=',
      'dogrula',
      'Dogrula=1',
    ]) {
      testWidgets('"$bad" is ignored', (tester) async {
        final env = LoginEnv(
          gateway: permanentGateway(),
          initialLocation: '/giris?donus=%2Fprofil&$bad',
        );
        await env.open(tester);
        expect(env.path, '/profil', reason: bad);
        expect(find.text('Güvenlik için tekrar giriş yap'), findsNothing);
      });
    }
  });

  group('return path helpers (A7.3)', () {
    test('/profil is an allowed return path', () {
      expect(sanitizeReturnPath('/profil'), '/profil');
      expect(sanitizeReturnPath('/profil?x=1#y'), '/profil');
      expect(sanitizeReturnPath('/profil/'), '/oyna');
      expect(sanitizeReturnPath('/profilx'), '/oyna');
      expect(sanitizeReturnPath('//profil'), '/oyna');
    });

    test('loginLocation adds dogrula only on request and never leaks it', () {
      expect(loginLocation('/profil'), '/giris?donus=%2Fprofil');
      expect(
        loginLocation('/profil', reauth: true),
        '/giris?donus=%2Fprofil&dogrula=1',
      );
      expect(
        loginLocation('https://evil.test', reauth: true),
        contains('%2Foyna'),
      );
    });

    test('isReauthQuery accepts exactly one dogrula=1', () {
      expect(isReauthQuery('donus=%2Fprofil&dogrula=1'), isTrue);
      expect(isReauthQuery('dogrula=1'), isTrue);
      for (final q in [
        '',
        'donus=%2Fprofil',
        'dogrula=0',
        'dogrula=true',
        'dogrula=%31',
        'dogrula=1&dogrula=1',
        'dogrula=1&dogrula=0',
        'dogrula=0&dogrula=1',
        'dogrula=',
        'dogrula',
        'xdogrula=1',
      ]) {
        expect(isReauthQuery(q), isFalse, reason: q);
      }
    });

    test('the profile route exists', () {
      expect(AppRoutes.profile, '/profil');
    });
  });
}
