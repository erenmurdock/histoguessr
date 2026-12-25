import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/auth/auth_gateway.dart';
import 'package:histoguessr/core/auth/login_intent_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../helpers/fake_auth_gateway.dart';
import '../../helpers/fake_game_api.dart';
import 'login_test_env.dart';

const _converted = AuthSnapshot(
  userId: 'guest-user-0001',
  isAnonymous: false,
  email: 'ada@example.com',
);

LoginEnv callbackEnv({
  FakeAuthGateway? gateway,
  String query = '?code=SECRET-CODE-123',
}) => LoginEnv(
  gateway: gateway,
  initialLocation: '/giris/donus$query',
  callback: Uri.parse('https://site.test/giris/donus$query'),
);

Future<void> seed(LoginIntent intent, String returnTo) async {
  await const LoginIntentStorage().save(
    LoginIntentRecord(intent: intent, returnTo: returnTo),
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'guest conversion: exchanges once, cleans the URL, returns (S2, S4, S13)',
    (tester) async {
      final gw = FakeAuthGateway()..afterExchange = _converted;
      final env = callbackEnv(gateway: gw);
      await seed(LoginIntent.link, '/oyun/abc-1');
      await env.open(tester);
      expect(env.path, '/oyun/abc-1');
      expect(env.uri.hasQuery, isFalse);
      expect(env.uri.toString().contains('SECRET'), isFalse);
      expect(gw.calls, ['exchange', 'refresh', 'signOut:others']);
      expect(gw.currentUserId, 'guest-user-0001');
    },
  );

  group('A11.0a nickname setup after sign-in', () {
    testWidgets('a converted guest without a chosen name goes to the setup, '
        'carrying the return path', (tester) async {
      final gw = FakeAuthGateway()..afterExchange = _converted;
      final env = callbackEnv(gateway: gw);
      env.api.myProfile = makeMyProfile(
        displayName: 'Kâşif1234',
        needsSetup: true,
      );
      await seed(LoginIntent.link, '/oyun/abc-1');
      await env.open(tester);
      expect(env.path, '/profil/kimlik');
      expect(env.uri.queryParameters, {'donus': '/oyun/abc-1'});
      expect(env.uri.toString().contains('SECRET'), isFalse);
    });

    testWidgets('a new account signing in (no guest) too', (tester) async {
      final gw = FakeAuthGateway()
        ..afterExchange = const AuthSnapshot(
          userId: 'perm-new',
          isAnonymous: false,
        );
      final env = callbackEnv(gateway: gw);
      env.api.myProfile = makeMyProfile(needsSetup: true);
      await seed(LoginIntent.signIn, '/gunluk');
      await env.open(tester);
      expect(env.path, '/profil/kimlik');
      expect(env.uri.queryParameters, {'donus': '/gunluk'});
    });

    testWidgets('a chosen name or a failed read: straight to the page', (
      tester,
    ) async {
      final gw = FakeAuthGateway()
        ..afterExchange = const AuthSnapshot(
          userId: 'perm-1',
          isAnonymous: false,
        );
      final env = callbackEnv(gateway: gw);
      env.api.myProfile = const NetworkError();
      await seed(LoginIntent.signIn, '/profil');
      await env.open(tester);
      expect(env.path, '/profil');
    });
  });

  testWidgets('a normal sign-in does not sign other sessions out', (
    tester,
  ) async {
    final gw = FakeAuthGateway()
      ..afterExchange = const AuthSnapshot(
        userId: 'perm-1',
        isAnonymous: false,
      );
    final env = callbackEnv(gateway: gw);
    await seed(LoginIntent.signIn, '/gunluk');
    await env.open(tester);
    expect(env.path, '/gunluk');
    expect(gw.calls, ['exchange']);
  });

  testWidgets('the exchange runs once even if the page rebuilds (S10)', (
    tester,
  ) async {
    final gw = FakeAuthGateway()..afterExchange = _converted;
    final env = callbackEnv(gateway: gw);
    await seed(LoginIntent.link, '/oyna');
    await env.open(tester);
    await tester.pumpWidget(env.app());
    await env.settle(tester);
    expect(gw.count('exchange'), 1);
  });

  testWidgets('a tampered stored return path cannot redirect off-site', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      LoginIntentStorage.key: '{"intent":"signIn","returnTo":"//evil.com"}',
    });
    final gw = FakeAuthGateway()
      ..afterExchange = const AuthSnapshot(userId: 'p', isAnonymous: false);
    final env = callbackEnv(gateway: gw);
    await env.open(tester);
    expect(env.path, '/oyna');
  });

  testWidgets('opened without auth parameters: back to the login page', (
    tester,
  ) async {
    final gw = FakeAuthGateway();
    final env = callbackEnv(gateway: gw, query: '');
    await seed(LoginIntent.link, '/gunluk');
    await env.open(tester);
    expect(env.path, '/giris');
    expect(env.uri.queryParameters['donus'], '/gunluk');
    expect(gw.calls, isEmpty);
  });

  testWidgets(
    'identity already exists: explanation, consent, never silent (S5)',
    (tester) async {
      final gw = FakeAuthGateway()
        ..failures['exchange'] = sb.AuthException(
          'Identity is already linked to another user',
          statusCode: 'identity_already_exists',
          code: 'server_error',
        );
      final env = callbackEnv(gateway: gw, query: '?error=server_error');
      await seed(LoginIntent.link, '/gunluk');
      await env.open(tester);
      expect(find.text('Bu Google hesabı zaten kayıtlı'), findsOneWidget);
      expect(
        find.text('Misafir oyunların bu hesaba aktarılacak.'),
        findsOneWidget,
      );
      expect(gw.calls, ['exchange']);
      // S2: the error query is gone from the address, the screen stays.
      expect(env.path, '/giris/donus');
      expect(env.uri.hasQuery, isFalse);
      expect(env.uri.toString().contains('error'), isFalse);

      // Cancel: no sign-in, back to the login page.
      await tester.tap(find.text('Vazgeç'));
      await env.settle(tester);
      expect(env.path, '/giris');
      expect(gw.calls, ['exchange']);
    },
  );

  testWidgets('identity conflict: "Bu hesapla giriş yap" signs in on purpose', (
    tester,
  ) async {
    final gw = FakeAuthGateway()
      ..failures['exchange'] = sb.AuthException(
        'x',
        statusCode: 'identity_already_exists',
        code: 'server_error',
      );
    final env = callbackEnv(gateway: gw, query: '?error=server_error');
    await seed(LoginIntent.link, '/gunluk');
    await env.open(tester);
    await tester.tap(find.text('Bu hesapla giriş yap'));
    await env.settle(tester);
    expect(gw.calls, ['exchange', 'startGoogleSignIn']);
    final stored = await takeIntent();
    expect(stored.intent, LoginIntent.signIn);
    expect(stored.returnTo, '/gunluk');
  });

  testWidgets('cancelled / wrong browser / expired give clear texts', (
    tester,
  ) async {
    final cases = {
      'access_denied': 'Giriş iptal edildi.',
      'flow_state_not_found': 'Giriş bu tarayıcıda tamamlanamadı. Girişi başlattığın tarayıcıda yeniden dene.',
      'otp_expired': 'Bu girişin süresi dolmuş ya da daha önce tamamlanmış. Yeniden giriş yap.',
    };
    for (final entry in cases.entries) {
      final gw = FakeAuthGateway()
        ..failures['exchange'] = sb.AuthException(
          'SECRET-TOKEN',
          code: entry.key,
        );
      final env = callbackEnv(gateway: gw);
      await env.open(tester);
      expect(find.text(entry.value), findsOneWidget, reason: entry.key);
      expect(find.textContaining('SECRET'), findsNothing);
      expect(env.path, '/giris/donus', reason: entry.key);
      expect(env.uri.hasQuery, isFalse, reason: entry.key);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('nothing is logged while handling a failing callback (S2)', (
    tester,
  ) async {
    final lines = <String?>[];
    final original = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) => lines.add(message);
    try {
      final gw = FakeAuthGateway()
        ..failures['exchange'] = sb.AuthException(
          'SECRET-TOKEN eyJ',
          code: 'weird',
        );
      final env = callbackEnv(gateway: gw);
      await env.open(tester);
      expect(find.textContaining('SECRET'), findsNothing);
      expect(env.uri.hasQuery, isFalse);
      expect(env.uri.toString().contains('SECRET'), isFalse);
      expect(find.text('Giriş tamamlanamadı'), findsOneWidget);
    } finally {
      debugPrint = original;
    }
    expect(lines.where((l) => (l ?? '').contains('SECRET')), isEmpty);
  });

  testWidgets('leaving the return page while the exchange runs: no '
      'unmounted-ref error, the sign-in still finishes, no late navigation', (
    tester,
  ) async {
    final gw = FakeAuthGateway()
      ..afterExchange = _converted
      ..exchangeGate = Completer<void>();
    final env = callbackEnv(gateway: gw);
    await seed(LoginIntent.link, '/oyun/abc-1');
    await env.open(tester);
    expect(gw.calls, ['exchange']);
    env.router.go('/oyna');
    await env.settle(tester);
    gw.exchangeGate!.complete();
    await env.settle(tester);
    expect(tester.takeException(), isNull);
    expect(gw.calls, ['exchange', 'refresh', 'signOut:others']);
    expect(gw.currentUserId, 'guest-user-0001');
    expect(env.path, '/oyna');
  });
}
