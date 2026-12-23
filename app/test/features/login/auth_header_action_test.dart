import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import 'package:histoguessr/app/app_router.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/admin_models.dart';
import 'package:histoguessr/core/auth/auth_gateway.dart';
import 'package:histoguessr/core/widgets/avatar_button.dart';
import 'package:histoguessr/core/widgets/avatar_image.dart';

import '../../helpers/fake_auth_gateway.dart';
import '../../helpers/fake_game_api.dart';
import '../play_setup/play_setup_test_env.dart';

void main() {
  group('guest', () {
    testWidgets('/oyna shows "Giriş yap" and opens the login with the page', (
      tester,
    ) async {
      final env = PlayEnv();
      await env.open(tester);
      expect(find.text('Giriş yap'), findsOneWidget);
      await tester.tap(find.text('Giriş yap'));
      await env.settle(tester);
      expect(env.path, '/giris');
      expect(
        env.router.routerDelegate.currentConfiguration.uri.queryParameters,
        {'donus': '/oyna'},
      );
    });

    testWidgets('/gunluk too, keeping its own path', (tester) async {
      final env = PlayEnv(initialLocation: AppRoutes.daily);
      env.api.dailyStatuses.add(makeDailyStatus());
      await env.open(tester);
      await tester.tap(find.text('Giriş yap'));
      await env.settle(tester);
      expect(
        env.router.routerDelegate.currentConfiguration.uri.queryParameters,
        {'donus': '/gunluk'},
      );
    });

    testWidgets('360 px: no overflow with the button in the bar', (
      tester,
    ) async {
      final env = PlayEnv();
      await env.open(tester, size: const Size(360, 800));
      expect(tester.takeException(), isNull);
      expect(find.text('Giriş yap'), findsOneWidget);
    });
  });

  group('permanent account', () {
    testWidgets('shows the chosen avatar and a sign-out menu (S9, A11.0a)', (
      tester,
    ) async {
      final gw = FakeAuthGateway(
        anonymous: false,
        email: 'eren@example.com',
        name: 'Eren Makraç',
      );
      final env = PlayEnv(authGateway: gw);
      await env.open(tester);
      expect(find.text('Giriş yap'), findsNothing);
      final button = tester.widget<AvatarButton>(find.byType(AvatarButton));
      expect(button.avatarId, 3);
      expect(
        find.descendant(
          of: find.byType(AvatarButton),
          matching: find.byType(AvatarImage),
        ),
        findsOneWidget,
      );
      expect(find.text('E'), findsNothing);

      await tester.tap(find.byType(AvatarButton));
      await tester.pump();
      expect(find.text('Çıkış yap'), findsOneWidget);
      expect(find.text('Profil'), findsOneWidget);
      await tester.tap(find.text('Çıkış yap'));
      await env.settle(tester);
      expect(gw.calls, ['signOut', 'signInAnonymously']);
      expect(gw.isAnonymous, isTrue);
      expect(env.path, '/oyna');
    });

    testWidgets('without a known avatar the initial is shown (A11.0a)', (
      tester,
    ) async {
      final gw = FakeAuthGateway(
        anonymous: false,
        email: 'eren@example.com',
        name: 'Eren Makraç',
      );
      final env = PlayEnv(authGateway: gw);
      env.api.myProfile = makeMyProfile(avatarId: null);
      await env.open(tester);
      expect(find.text('E'), findsOneWidget);
      expect(find.byType(AvatarImage), findsNothing);
    });

    testWidgets('the avatar has a semantic label', (tester) async {
      final gw = FakeAuthGateway(anonymous: false, email: 'eren@example.com');
      final env = PlayEnv(authGateway: gw);
      await env.open(tester);
      final handle = tester.ensureSemantics();
      expect(find.bySemanticsLabel('Hesap menüsü'), findsOneWidget);
      handle.dispose();
    });
  });

  test('avatar initial: name first, else e-mail; Turkish upper case', () {
    String of({String? name, String? email}) => AuthSnapshot(
      userId: 'u',
      isAnonymous: false,
      name: name,
      email: email,
    ).initial;
    expect(of(name: 'Eren Makraç', email: 'm@x.co'), 'E');
    expect(of(email: 'makrac@x.co'), 'M');
    expect(of(name: 'ilker', email: 'a@x.co'), 'İ');
    expect(of(name: 'ışık'), 'I');
    expect(of(name: 'şule'), 'Ş');
    expect(of(name: '  ', email: 'ç@x.co'), 'Ç');
  });

  test('snapshot from a user: metadata name, else identity, else none', () {
    sb.User user({Map<String, dynamic>? meta, List<sb.UserIdentity>? ids}) =>
        sb.User(
          id: 'u1',
          appMetadata: const {},
          userMetadata: meta,
          aud: 'authenticated',
          createdAt: '2026-11-18T00:00:00Z',
          email: 'makrac@x.co',
          identities: ids,
        );
    sb.UserIdentity google(Map<String, dynamic> data) => sb.UserIdentity(
      id: 'i1',
      userId: 'u1',
      identityData: data,
      identityId: 'i1',
      provider: 'google',
      createdAt: '2026-11-18T00:00:00Z',
      lastSignInAt: '2026-11-18T00:00:00Z',
    );

    expect(
      authSnapshotFromUser(user(meta: {'full_name': 'Eren', 'name': 'X'}))
          ?.name,
      'Eren',
    );
    expect(authSnapshotFromUser(user(meta: {'name': 'Eren'}))?.name, 'Eren');
    // Right after linking: metadata empty, the identity has the name.
    final fromIdentity = authSnapshotFromUser(
      user(
        meta: {},
        ids: [
          google({'name': 'Eren Makraç'}),
        ],
      ),
    );
    expect(fromIdentity?.name, 'Eren Makraç');
    expect(fromIdentity?.initial, 'E');
    // Nothing anywhere: the e-mail's first letter.
    expect(authSnapshotFromUser(user())?.initial, 'M');
    expect(authSnapshotFromUser(null), isNull);
  });

  test('AuthSnapshot.initial', () {
    expect(
      const AuthSnapshot(userId: 'u', isAnonymous: false, name: 'ayşe').initial,
      'A',
    );
    expect(
      const AuthSnapshot(
        userId: 'u',
        isAnonymous: false,
        email: 'b@x.co',
      ).initial,
      'B',
    );
    expect(const AuthSnapshot(userId: 'u', isAnonymous: false).initial, '?');
  });

  group('admin entry (A8.1b)', () {
    testWidgets('an admin gets "Yönetici paneli" and it opens the panel', (
      tester,
    ) async {
      final gw = FakeAuthGateway(anonymous: false, email: 'admin@example.com');
      final env = PlayEnv(authGateway: gw);
      env.api.adminStatus = const AdminStatus(
        isAdmin: true,
        mfaEnrolled: true,
        aal: 'aal2',
      );
      await env.open(tester);
      await tester.tap(find.byType(AvatarButton));
      await tester.pump();
      expect(find.text('Yönetici paneli'), findsOneWidget);
      // Between "Profil" and "Çıkış yap".
      final profile = tester.getTopLeft(find.text('Profil')).dy;
      final admin = tester.getTopLeft(find.text('Yönetici paneli')).dy;
      final out = tester.getTopLeft(find.text('Çıkış yap')).dy;
      expect(profile < admin && admin < out, isTrue);
      await tester.tap(find.text('Yönetici paneli'));
      await env.settle(tester);
      await env.settle(tester);
      expect(env.path, '/admin');
    });

    testWidgets('an ordinary account has no admin item', (tester) async {
      final gw = FakeAuthGateway(anonymous: false, email: 'eren@example.com');
      final env = PlayEnv(authGateway: gw);
      await env.open(tester);
      await tester.tap(find.byType(AvatarButton));
      await tester.pump();
      expect(find.text('Çıkış yap'), findsOneWidget);
      expect(find.text('Yönetici paneli'), findsNothing);
    });

    testWidgets('a guest has no menu and asks the server nothing', (
      tester,
    ) async {
      final env = PlayEnv();
      await env.open(tester);
      expect(find.text('Yönetici paneli'), findsNothing);
      expect(env.api.adminStatusCalls, 0);
    });

    testWidgets('a failed status read hides the item instead of breaking', (
      tester,
    ) async {
      final gw = FakeAuthGateway(anonymous: false, email: 'admin@example.com');
      final env = PlayEnv(authGateway: gw);
      env.api.adminStatus = const NetworkError();
      await env.open(tester);
      await tester.tap(find.byType(AvatarButton));
      await tester.pump();
      expect(find.text('Yönetici paneli'), findsNothing);
      expect(find.text('Çıkış yap'), findsOneWidget);
    });
  });

  // Sentry (canlı) root cause: signing out ends the session, the account
  // menu (and its widget ref) disappears before the new guest session is
  // ready; finishing the sign-out used that ref afterwards and threw.
  testWidgets('menu "Çıkış yap" with a slow guest session: the menu is gone '
      'meanwhile, no unmounted-ref error, still lands on /oyna', (
    tester,
  ) async {
    final gw = FakeAuthGateway(
      anonymous: false,
      email: 'eren@example.com',
      name: 'Eren Makraç',
    )..anonymousGate = Completer<void>();
    final env = PlayEnv(authGateway: gw);
    await env.open(tester);
    await tester.tap(find.byType(AvatarButton));
    await tester.pump();
    await tester.tap(find.text('Çıkış yap'));
    await env.settle(tester);
    expect(find.byType(AvatarButton), findsNothing, reason: 'menu unmounted');
    gw.anonymousGate!.complete();
    await env.settle(tester);
    expect(tester.takeException(), isNull);
    expect(gw.calls, ['signOut', 'signInAnonymously']);
    expect(gw.isAnonymous, isTrue);
    expect(env.path, '/oyna');
    expect(find.text('Giriş yap'), findsOneWidget);
  });
}
