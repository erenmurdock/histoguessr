import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/app/app_router.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/identity_models.dart';
import 'package:histoguessr/core/widgets/app_button.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_auth_gateway.dart';
import '../../helpers/fake_game_api.dart';
import '../play_setup/play_setup_test_env.dart';

FakeAuthGateway permanent() => FakeAuthGateway(
  userId: 'perm-user-0001',
  anonymous: false,
  email: 'eren@example.com',
  name: 'Eren Makraç',
);

PlayEnv setupEnv({
  String location = '${AppRoutes.profileSetup}?donus=/profil',
  FakeAuthGateway? gateway,
  Locale locale = const Locale('tr'),
}) {
  final env = PlayEnv(
    authGateway: gateway ?? permanent(),
    initialLocation: location,
    locale: locale,
  );
  env.api.myProfile = makeMyProfile(
    displayName: 'Kâşif1234',
    avatarId: 5,
    needsSetup: true,
  );
  return env;
}

Finder nameField() => find.descendant(
  of: find.byKey(const ValueKey('nickname-field')),
  matching: find.byType(TextField),
);
Finder continueButton() => find.byKey(const ValueKey('identity-continue'));
const debounce = Duration(milliseconds: 450);

NicknameCheck refused(String code) =>
    NicknameCheck(available: false, code: code, normalized: 'x');

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('one-time setup screen', () {
    testWidgets('defaults are ready: one click keeps the name and avatar', (
      tester,
    ) async {
      final env = setupEnv();
      await env.open(tester, size: const Size(1440, 1000));
      expect(find.text('Takma adını ve avatarını seç'), findsOneWidget);
      expect(find.text('Kâşif1234'), findsOneWidget);
      expect(find.byKey(const ValueKey('avatar-preview')), findsOneWidget);
      expect(find.byKey(const ValueKey('avatar-check')), findsOneWidget);
      // No skip button.
      expect(find.text('Atla'), findsNothing);
      expect(tester.widget<AppButton>(continueButton()).onPressed, isNotNull);
      await tester.tap(continueButton());
      await env.settle(tester);
      expect(env.api.setProfileCalls, [(name: 'Kâşif1234', avatar: 5)]);
      expect(env.path, '/profil');
      // The unchanged own name is never "checked".
      expect(env.api.checkCalls, isEmpty);
    });

    testWidgets('choosing another avatar and name sends both', (tester) async {
      final env = setupEnv();
      await env.open(tester, size: const Size(1440, 1000));
      await tester.tap(find.byKey(const ValueKey('avatar-choice-11')));
      await tester.enterText(nameField(), '  Ada   Bir ');
      await tester.pump(debounce);
      await env.settle(tester);
      expect(find.text('Bu ad kullanılabilir.'), findsOneWidget);
      await tester.tap(continueButton());
      await env.settle(tester);
      expect(env.api.setProfileCalls, [(name: 'Ada Bir', avatar: 11)]);
      expect(env.path, '/profil');
    });

    testWidgets('a taken name: message, edit, continue', (tester) async {
      final env = setupEnv();
      env.api.nameError = const NicknameTaken();
      await env.open(tester, size: const Size(1440, 1000));
      await tester.tap(continueButton());
      await env.settle(tester);
      expect(
        find.text('Bu ad başka bir oyuncuda. Başka bir ad dene.'),
        findsOneWidget,
      );
      expect(env.path, AppRoutes.profileSetup);
      expect(
        tester.widget<AppButton>(continueButton()).onPressed,
        isNull,
        reason: 'the known-taken name cannot be sent again',
      );

      env.api.nameError = null;
      await tester.enterText(nameField(), 'Kâşif12345');
      await tester.pump(debounce);
      await env.settle(tester);
      expect(
        find.text('Bu ad başka bir oyuncuda. Başka bir ad dene.'),
        findsNothing,
      );
      await tester.tap(continueButton());
      await env.settle(tester);
      expect(env.path, '/profil');
    });

    testWidgets('live check: debounced, only the last answer counts', (
      tester,
    ) async {
      final env = setupEnv();
      env.api.nicknameChecks['Ada Bir'] = refused('nickname_taken');
      await env.open(tester, size: const Size(1440, 1000));
      await tester.enterText(nameField(), 'Ad');
      await tester.enterText(nameField(), 'Ada');
      await tester.enterText(nameField(), 'Ada B');
      await tester.enterText(nameField(), 'Ada Bir');
      expect(find.text('Kontrol ediliyor…'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 200));
      expect(env.api.checkCalls, isEmpty, reason: 'still waiting');
      await tester.pump(debounce);
      await env.settle(tester);
      expect(env.api.checkCalls, ['Ada Bir']);
      expect(
        find.text('Bu ad başka bir oyuncuda. Başka bir ad dene.'),
        findsOneWidget,
      );

      // A slow answer for an older text does not overwrite a newer one.
      final gate = Completer<void>();
      env.api.checkGate = gate;
      await tester.enterText(nameField(), 'Ada Bir'); // asks again (taken)
      await tester.pump(debounce);
      await tester.enterText(nameField(), 'Ada İki'); // free
      await tester.pump(debounce);
      gate.complete();
      await env.settle(tester);
      expect(env.api.checkCalls.last, 'Ada İki');
      expect(find.text('Bu ad kullanılabilir.'), findsOneWidget);
      expect(
        find.text('Bu ad başka bir oyuncuda. Başka bir ad dene.'),
        findsNothing,
      );
    });

    testWidgets('every refusal code has its own text', (tester) async {
      final env = setupEnv();
      env.api.nicknameChecks
        ..['Ayrilmis Ad'] = refused('nickname_reserved')
        ..['Gecersiz Ad'] = refused('nickname_invalid')
        ..['Sinirli Ad'] = refused('nickname_rate_limited');
      await env.open(tester, size: const Size(1440, 1000));
      for (final (name, text) in [
        ('Ayrilmis Ad', 'Bu ad kullanılamaz. Başka bir ad dene.'),
        (
          'Gecersiz Ad',
          'Takma ad 3–20 karakter olmalı; harf, rakam, boşluk ve _ . - kullanılabilir.',
        ),
        ('Sinirli Ad', 'Takma adını 30 günde en çok 3 kez değiştirebilirsin.'),
      ]) {
        await tester.enterText(nameField(), name);
        await tester.pump(debounce);
        await env.settle(tester);
        expect(find.text(text), findsOneWidget, reason: name);
      }
      env.api.checkError = const NicknameCheckLimited();
      await tester.enterText(nameField(), 'Cok Sik');
      await tester.pump(debounce);
      await env.settle(tester);
      expect(
        find.text('Çok sık kontrol ettin. Biraz bekleyip tekrar dene.'),
        findsOneWidget,
      );
      // A network failure of the check is not a verdict.
      env.api.checkError = const NetworkError();
      await tester.enterText(nameField(), 'Ag Hatasi');
      await tester.pump(debounce);
      await env.settle(tester);
      expect(tester.widget<AppButton>(continueButton()).onPressed, isNotNull);
    });

    testWidgets('format problems are shown at once, without a request', (
      tester,
    ) async {
      final env = setupEnv();
      await env.open(tester, size: const Size(1440, 1000));
      await tester.enterText(nameField(), '12');
      await env.settle(tester);
      expect(find.text('En az 3 karakter olmalı.'), findsOneWidget);
      await tester.enterText(nameField(), '1234');
      await tester.pump(debounce);
      await env.settle(tester);
      expect(find.text('En az bir harf içermeli.'), findsOneWidget);
      expect(tester.widget<AppButton>(continueButton()).onPressed, isNull);
      expect(env.api.checkCalls, isEmpty);
    });

    testWidgets('an old name that breaks the rules must be changed', (
      tester,
    ) async {
      final env = setupEnv();
      env.api.myProfile = makeMyProfile(
        displayName: 'AB',
        avatarId: 2,
        needsSetup: true,
      );
      await env.open(tester, size: const Size(1440, 1000));
      expect(find.text('En az 3 karakter olmalı.'), findsOneWidget);
      expect(tester.widget<AppButton>(continueButton()).onPressed, isNull);
    });

    testWidgets('the return path is sanitised; this page is never one', (
      tester,
    ) async {
      for (final bad in ['//evil.com', 'https://evil.com', '/profil/kimlik']) {
        final env = setupEnv(
          location:
              '${AppRoutes.profileSetup}?donus=${Uri.encodeQueryComponent(bad)}',
        );
        await env.open(tester, size: const Size(1440, 1000));
        await tester.tap(continueButton());
        await env.settle(tester);
        expect(env.path, '/oyna', reason: bad);
      }
    });

    testWidgets('a guest is sent to the play page; no request', (tester) async {
      final env = setupEnv(gateway: FakeAuthGateway());
      await env.open(tester);
      expect(env.path, '/oyna');
      expect(env.api.setProfileCalls, isEmpty);
    });

    testWidgets('an account that already chose goes straight on', (
      tester,
    ) async {
      final env = setupEnv(location: '${AppRoutes.profileSetup}?donus=/gunluk');
      env.api.myProfile = makeMyProfile();
      env.api.dailyStatuses.add(makeDailyStatus());
      await env.open(tester);
      expect(env.path, '/gunluk');
    });

    testWidgets('English texts', (tester) async {
      final env = setupEnv(locale: const Locale('en'));
      await env.open(tester, size: const Size(1440, 1000));
      expect(find.text('Choose your nickname and avatar'), findsOneWidget);
      expect(find.text('Continue'), findsOneWidget);
      expect(find.text('Nickname'), findsOneWidget);
    });
  });

  group('setup guard', () {
    testWidgets('/oyna sends an account without a chosen name to the setup, '
        'then back', (tester) async {
      final env = PlayEnv(authGateway: permanent());
      env.api.myProfile = makeMyProfile(
        displayName: 'Kâşif0042',
        needsSetup: true,
      );
      await env.open(tester, size: const Size(1440, 1000));
      expect(env.path, AppRoutes.profileSetup);
      expect(
        env.router.routerDelegate.currentConfiguration.uri.queryParameters,
        {'donus': '/oyna'},
      );
      await tester.tap(continueButton());
      await env.settle(tester);
      expect(env.path, '/oyna');
      expect(env.api.setProfileCalls, hasLength(1));
    });

    testWidgets('/profil and /gunluk too', (tester) async {
      for (final loc in [AppRoutes.profile, AppRoutes.daily]) {
        final env = PlayEnv(authGateway: permanent(), initialLocation: loc);
        env.api.myProfile = makeMyProfile(needsSetup: true);
        env.api.dailyStatuses.add(makeDailyStatus());
        await env.open(tester, size: const Size(1440, 1000));
        expect(env.path, AppRoutes.profileSetup, reason: loc);
      }
    });

    testWidgets('no redirect (and no request) for guests', (tester) async {
      final env = PlayEnv();
      await env.open(tester);
      expect(env.path, '/oyna');
      expect(env.api.myProfileCalls, 0);
    });

    testWidgets('no redirect for a chosen name', (tester) async {
      final env = PlayEnv(authGateway: permanent());
      await env.open(tester);
      expect(env.path, '/oyna');
      expect(env.api.myProfileCalls, greaterThan(0));
    });

    testWidgets('a failed read does not block the page', (tester) async {
      final env = PlayEnv(authGateway: permanent());
      env.api.myProfile = const NetworkError();
      await env.open(tester);
      expect(env.path, '/oyna');
      expect(find.text('Takma adını ve avatarını seç'), findsNothing);
    });
  });
}
