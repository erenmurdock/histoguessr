import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/auth/pending_code_storage.dart';
import 'package:histoguessr/core/auth/session_store_stub.dart';
import 'package:histoguessr/core/widgets/app_button.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../helpers/fake_auth_gateway.dart';
import '../../helpers/fake_game_api.dart';
import '../../helpers/golden_helpers.dart';
import 'login_test_env.dart';
import 'reauth_login_test.dart' show permanentGateway;

const _mail = 'ada@example.com';
const _reauth = '/giris?donus=%2Fprofil&dogrula=1';
const _wrong =
    'Kod yanlış ya da süresi dolmuş. Kontrol et ya da yeni bir kod iste.';

final _field = find.byKey(const ValueKey('login-code'));
final _input = find.descendant(of: _field, matching: find.byType(TextField));
final _submit = find.byKey(const ValueKey('login-code-submit'));

TextField _box(WidgetTester tester) => tester.widget<TextField>(_input);
String _typed(WidgetTester tester) => _box(tester).controller!.text;

/// Opens the page and asks for a code.
Future<LoginEnv> _askCode(
  WidgetTester tester, {
  FakeAuthGateway? gateway,
  String? location,
  Size size = const Size(1536, 730),
  MemorySessionStore? tab,
  Locale locale = const Locale('tr'),
}) async {
  final env = LoginEnv(
    gateway: gateway,
    initialLocation: location ?? '/giris?donus=/gunluk',
    tab: tab,
    locale: locale,
  );
  await env.open(tester, size: size);
  if (location != _reauth) {
    await tester.enterText(find.byType(TextField), _mail);
  }
  final send = find.text(
    locale.languageCode == 'tr' ? 'Giriş kodu gönder' : 'Send sign-in code',
  );
  await tester.ensureVisible(send);
  await tester.pump();
  await tester.tap(send);
  await env.settle(tester);
  expect(_field, findsOneWidget);
  return env;
}

Future<void> _enter(WidgetTester tester, LoginEnv env, String code) async {
  await tester.enterText(_input, code);
  await tester.pump();
  await tester.tap(_submit);
  await env.settle(tester);
}

List<String> _verifies(LoginEnv env) => [
  for (final c in env.gateway.calls)
    if (c.startsWith('verify:')) c,
];

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('signing in with the code', () {
    testWidgets('guest + new address: same account, back to the page', (
      tester,
    ) async {
      final env = await _askCode(tester);
      await _enter(tester, env, '123456');
      expect(env.path, '/gunluk');
      expect(env.uri.hasQuery, isFalse);
      expect(env.gateway.calls, [
        'updateEmail:$_mail',
        'verify:emailChange:$_mail',
        'refresh',
        'signOut:others',
      ]);
      expect(env.gateway.currentUserId, 'guest-user-0001');
      expect(env.tab.read(PendingCodeStorage.key), isNull);
      // The record for the redirect page is used up too.
      expect((await takeIntent()).returnTo, '/oyna');
    });

    testWidgets('guest + registered address: the games move over', (
      tester,
    ) async {
      final env = await _askCode(
        tester,
        gateway: FakeAuthGateway()..registered.add(_mail),
      );
      await _enter(tester, env, '123456');
      expect(_verifies(env), ['verify:email:$_mail']);
      expect(env.gateway.calls, isNot(contains('signOut:others')));
      expect(env.api.claimedTokens, [FakeGameApi.ticketToken]);
      expect(await takeTicketToken(), isNull);
      expect(env.path, '/gunluk');
    });

    testWidgets('dogrula=1: own address, back to the profile, no transfer', (
      tester,
    ) async {
      final env = await _askCode(
        tester,
        gateway: permanentGateway(),
        location: _reauth,
      );
      await _enter(tester, env, '123456');
      expect(env.gateway.calls, [
        'otp:eren@example.com:existing',
        'verify:email:eren@example.com',
      ]);
      expect(env.api.claimedTokens, isEmpty);
      expect(env.path, '/profil');
    });

    testWidgets('no chosen name yet: name page first, with the return page', (
      tester,
    ) async {
      final env = await _askCode(tester);
      env.api.myProfile = makeMyProfile(
        displayName: 'Kâşif1234',
        needsSetup: true,
      );
      await _enter(tester, env, '123456');
      expect(env.uri.toString(), '/profil/kimlik?donus=%2Fgunluk');
    });

    testWidgets('waits for the transfer before leaving', (tester) async {
      final gw = FakeAuthGateway()..codeGate = Completer<void>();
      final env = await _askCode(tester, gateway: gw);
      await tester.enterText(_input, '123456');
      await tester.pump();
      await tester.tap(_submit);
      await tester.pump();
      expect(find.text('Kontrol ediliyor…'), findsOneWidget);
      // The new session is visible while the check has not returned yet.
      gw.set(permanent());
      await env.settle(tester);
      expect(env.path, '/giris');
      gw.codeGate!.complete();
      await env.settle(tester);
      expect(env.path, '/gunluk');
    });

    testWidgets('leaving the page meanwhile: the steps still finish', (
      tester,
    ) async {
      final gw = FakeAuthGateway()
        ..registered.add(_mail)
        ..codeGate = Completer<void>();
      final env = await _askCode(tester, gateway: gw);
      await _enter(tester, env, '123456');
      env.router.go('/oyna');
      await env.settle(tester);
      gw.codeGate!.complete();
      await env.settle(tester);
      expect(tester.takeException(), isNull);
      expect(env.path, '/oyna');
      expect(env.api.claimedTokens, [FakeGameApi.ticketToken]);
      expect(env.tab.read(PendingCodeStorage.key), isNull);
    });

    testWidgets('a double tap and Enter check once', (tester) async {
      final gw = FakeAuthGateway()..codeGate = Completer<void>();
      final env = await _askCode(tester, gateway: gw);
      await tester.enterText(_input, '123456');
      await tester.pump();
      await tester.tap(_submit);
      await tester.tap(_submit, warnIfMissed: false);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await env.settle(tester);
      expect(gw.emailCodes, ['123456']);
      gw.codeGate!.complete();
      await env.settle(tester);
    });
  });

  group('the field', () {
    testWidgets('number keyboard, one-time-code autofill, focused', (
      tester,
    ) async {
      await _askCode(tester);
      final box = _box(tester);
      expect(box.keyboardType, TextInputType.number);
      expect(box.autofillHints, [AutofillHints.oneTimeCode]);
      expect(box.focusNode!.hasFocus, isTrue);
      expect(find.text('Google ile devam et'), findsNothing);
      expect(find.text('veya'), findsNothing);
    });

    testWidgets('"123 456" fits, more digits do not; nothing is sent alone', (
      tester,
    ) async {
      final env = await _askCode(tester);
      await tester.enterText(_input, ' 123 456 ');
      await tester.pump();
      expect(_typed(tester), '123456');
      expect(_verifies(env), isEmpty);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await env.settle(tester);
      expect(env.gateway.emailCodes, ['123456']);
    });

    testWidgets('too short: a hint, no request; typing removes it', (
      tester,
    ) async {
      final env = await _askCode(tester);
      await _enter(tester, env, '12345');
      expect(find.text('6 haneli kodu yaz.'), findsOneWidget);
      expect(_verifies(env), isEmpty);
      await tester.enterText(_input, '123456');
      await tester.pump();
      expect(find.text('6 haneli kodu yaz.'), findsNothing);
    });
  });

  group('refusals', () {
    testWidgets('wrong code: message, empty focused field, try again', (
      tester,
    ) async {
      final env = await _askCode(tester);
      await _enter(tester, env, '999999');
      expect(find.text(_wrong), findsOneWidget);
      expect(_typed(tester), isEmpty);
      expect(_box(tester).focusNode!.hasFocus, isTrue);
      expect(env.uri.toString(), isNot(contains('999999')));
      expect(env.tab.read(PendingCodeStorage.key), isNot(contains('999999')));
      final prefs = await SharedPreferences.getInstance();
      for (final k in prefs.getKeys()) {
        expect('${prefs.get(k)}', isNot(contains('999999')), reason: k);
      }
      await _enter(tester, env, '123456');
      expect(env.path, '/gunluk');
    });

    testWidgets('server trouble: general text, the code stays', (tester) async {
      final env = await _askCode(tester);
      env.gateway.failures['verifyEmailCode'] = sb.AuthRetryableFetchException(
        message: 'x',
        statusCode: '503',
      );
      await _enter(tester, env, '123456');
      expect(
        find.text('Giriş yapılamadı. Biraz sonra tekrar dene.'),
        findsOneWidget,
      );
      expect(_typed(tester), '123456');
    });

    testWidgets('429: the button is locked for 30 s', (tester) async {
      final env = await _askCode(tester);
      env.gateway.failures['verifyEmailCode'] = sb.AuthApiException(
        'x',
        statusCode: '429',
        code: 'over_request_rate_limit',
      );
      await _enter(tester, env, '123456');
      expect(
        find.text('Çok fazla deneme yapıldı. Biraz bekleyip tekrar dene.'),
        findsOneWidget,
      );
      expect(_typed(tester), '123456');
      env.gateway.failures.clear();
      await tester.tap(_submit, warnIfMissed: false);
      await env.settle(tester);
      expect(_verifies(env), hasLength(1));
      env.clock.advance(const Duration(seconds: 30));
      env.ticker.tick();
      await tester.pump();
      await tester.tap(_submit);
      await env.settle(tester);
      expect(env.path, '/gunluk');
    });

    testWidgets('known and unknown addresses look the same (S3)', (
      tester,
    ) async {
      Future<String> run(bool registered) async {
        final gw = FakeAuthGateway();
        if (registered) gw.registered.add(_mail);
        final env = await _askCode(tester, gateway: gw);
        final before = [
          for (final t in tester.widgetList<Text>(find.byType(Text))) t.data,
        ];
        await _enter(tester, env, '999999');
        final after = [
          for (final t in tester.widgetList<Text>(find.byType(Text))) t.data,
        ];
        await tester.pumpWidget(const SizedBox());
        return '$before $after';
      }

      expect(await run(true), await run(false));
    });
  });

  group('asking again', () {
    testWidgets('after 60 s, on the same screen, with the new kind of code', (
      tester,
    ) async {
      final env = await _askCode(tester);
      expect(find.text('Tekrar gönder (60 sn)'), findsOneWidget);
      env.clock.advance(const Duration(seconds: 60));
      env.ticker.tick();
      await tester.pump();
      await tester.enterText(_input, '111');
      // Meanwhile somebody registered the address.
      env.gateway.registered.add(_mail);
      await tester.tap(find.text('Tekrar gönder'));
      await env.settle(tester);
      expect(_field, findsOneWidget);
      expect(_typed(tester), isEmpty);
      expect(find.text('Tekrar gönder (60 sn)'), findsOneWidget);
      await _enter(tester, env, '123456');
      expect(_verifies(env), ['verify:email:$_mail']);
    });

    testWidgets('failed: the old code can still be typed', (tester) async {
      final env = await _askCode(tester);
      env.clock.advance(const Duration(seconds: 60));
      env.ticker.tick();
      await tester.pump();
      await tester.enterText(_input, '123');
      env.gateway.failures['updateEmail'] = sb.AuthRetryableFetchException(
        message: 'x',
      );
      await tester.tap(find.text('Tekrar gönder'));
      await env.settle(tester);
      expect(_typed(tester), '123');
      await _enter(tester, env, '123456');
      expect(env.path, '/gunluk');
    });
  });

  group('coming back after a reload', () {
    Future<LoginEnv> reload(
      WidgetTester tester,
      LoginEnv old, {
      required Duration after,
      FakeAuthGateway? gateway,
      String location = '/giris?donus=/gunluk',
    }) async {
      await tester.pumpWidget(const SizedBox());
      final env = LoginEnv(
        gateway: gateway,
        initialLocation: location,
        tab: old.tab,
        now: old.clock().add(after),
      );
      await env.open(tester);
      return env;
    }

    testWidgets('the code screen is back and its countdown goes on', (
      tester,
    ) async {
      final old = await _askCode(tester);
      final env = await reload(tester, old, after: const Duration(seconds: 45));
      expect(find.textContaining(_mail), findsOneWidget);
      expect(find.text('Tekrar gönder (15 sn)'), findsOneWidget);
      env.clock.advance(const Duration(seconds: 15));
      env.ticker.tick();
      await tester.pump();
      expect(find.text('Tekrar gönder'), findsOneWidget);
      await _enter(tester, env, '123456');
      expect(_verifies(env), ['verify:emailChange:$_mail']);
      expect(env.path, '/gunluk');
    });

    testWidgets('dogrula=1 comes back too', (tester) async {
      final old = await _askCode(
        tester,
        gateway: permanentGateway(),
        location: _reauth,
      );
      await reload(
        tester,
        old,
        after: const Duration(minutes: 2),
        gateway: permanentGateway(),
        location: _reauth,
      );
      expect(_field, findsOneWidget);
      expect(find.text('Geri dön'), findsOneWidget);
    });

    testWidgets('not after 15 minutes', (tester) async {
      final old = await _askCode(tester);
      final env = await reload(tester, old, after: const Duration(minutes: 15));
      expect(_field, findsNothing);
      expect(env.tab.read(PendingCodeStorage.key), isNull);
    });

    testWidgets('not for somebody else', (tester) async {
      final old = await _askCode(tester);
      final env = await reload(
        tester,
        old,
        after: const Duration(minutes: 1),
        gateway: permanentGateway(),
        location: _reauth,
      );
      expect(_field, findsNothing);
      expect(env.tab.read(PendingCodeStorage.key), isNull);
    });

    for (final (label, location) in [
      ('Farklı bir adres kullan', '/giris?donus=/gunluk'),
      ('Geri dön', _reauth),
    ]) {
      testWidgets('"$label" shows the form and forgets it', (tester) async {
        final env = await _askCode(
          tester,
          gateway: location == _reauth ? permanentGateway() : null,
          location: location,
        );
        await tester.tap(find.text(label));
        await env.settle(tester);
        expect(_field, findsNothing);
        expect(find.text('Google ile devam et'), findsOneWidget);
        expect(env.tab.read(PendingCodeStorage.key), isNull);
      });
    }
  });

  for (final size in const [Size(360, 740), Size(390, 844), Size(1536, 730)]) {
    for (final lang in ['tr', 'en']) {
      testWidgets('fits ${size.width.toInt()}x${size.height.toInt()} $lang', (
        tester,
      ) async {
        final env = await _askCode(tester, size: size, locale: Locale(lang));
        expect(tester.takeException(), isNull);
        await _enter(tester, env, '999999');
        expect(tester.takeException(), isNull);
        expect(tester.getRect(_submit).bottom, lessThan(size.height));
      });
    }
  }

  // Last: the real fonts stay loaded, and only with them a pair fits.
  group('second line of buttons', () {
    setUpAll(loadGoldenFonts);
    for (final (w, h) in const [(360.0, 740.0), (390.0, 844.0)]) {
      testWidgets('${w.toInt()}: stacked buttons fill the line, a pair that '
          'fits keeps its own widths', (tester) async {
        Finder button(String label) => find.descendant(
          of: find.widgetWithText(AppButton, label),
          matching: find.byType(DecoratedBox),
        );
        await _askCode(tester, size: Size(w, h));
        final line = tester.getRect(
          find.descendant(of: _submit, matching: find.byType(DecoratedBox)),
        );
        final again = tester.getRect(button('Tekrar gönder (60 sn)'));
        final other = tester.getRect(button('Farklı bir adres kullan'));
        expect(other.top, greaterThan(again.bottom));
        for (final r in [again, other]) {
          expect((r.left, r.right), (line.left, line.right));
        }

        await tester.pumpWidget(const SizedBox());
        await _askCode(
          tester,
          gateway: permanentGateway(),
          location: _reauth,
          size: Size(w, h),
        );
        final left = tester.getRect(button('Tekrar gönder (60 sn)'));
        final back = tester.getRect(button('Geri dön'));
        expect(back.top, left.top);
        expect(back.left, greaterThan(left.right));
        expect(back.right, lessThan(line.right));
      });
    }
  });
}
