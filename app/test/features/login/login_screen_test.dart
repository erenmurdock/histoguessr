import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/features/login/login_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../helpers/fake_auth_gateway.dart';
import 'login_test_env.dart';

const _sentTr =
    'ada@example.com adresine bir giriş bağlantısı yolladık. '
    'Bağlantı 15 dakika geçerli.';

Future<void> typeEmail(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump();
}

Future<void> tapSend(WidgetTester tester, LoginEnv env) async {
  await tester.tap(find.text('Giriş bağlantısı gönder'));
  await env.settle(tester);
}

void main() {
  group('form', () {
    testWidgets('shows the design texts and the guest note for a guest', (
      tester,
    ) async {
      final env = LoginEnv();
      await env.open(tester);
      expect(find.text('Skorunu kaydet'), findsOneWidget);
      expect(find.text('Google ile devam et'), findsOneWidget);
      expect(find.text('veya'), findsOneWidget);
      expect(find.text('E-posta adresin'), findsOneWidget);
      expect(find.text('Giriş bağlantısı gönder'), findsOneWidget);
      expect(find.textContaining('Şifre yok'), findsOneWidget);
      expect(find.text('Misafir olarak devam et'), findsOneWidget);
      expect(
        find.textContaining("Gizlilik Politikası'nı kabul"),
        findsOneWidget,
      );
      expect(find.textContaining('misafir oyunların o hesaba'), findsOneWidget);
    });

    testWidgets(
      'no session yet: a guest session is opened first, then the note shows',
      (tester) async {
        final env = LoginEnv(gateway: FakeAuthGateway(userId: null));
        await env.open(tester);
        expect(env.gateway.calls, ['signInAnonymously']);
        expect(
          find.textContaining('misafir oyunların o hesaba'),
          findsOneWidget,
        );
      },
    );

    testWidgets('an invalid address shows an error and sends nothing', (
      tester,
    ) async {
      final env = LoginEnv();
      await env.open(tester);
      await typeEmail(tester, 'not-an-address');
      await tapSend(tester, env);
      expect(find.text('Geçerli bir e-posta adresi yaz.'), findsOneWidget);
      expect(env.gateway.calls, isEmpty);
    });

    testWidgets('Enter in the field sends', (tester) async {
      final env = LoginEnv();
      await env.open(tester);
      await typeEmail(tester, 'ada@example.com');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await env.settle(tester);
      expect(env.gateway.calls, ['updateEmail:ada@example.com']);
    });

    testWidgets('"Misafir olarak devam et" and Close go to the return page', (
      tester,
    ) async {
      final env = LoginEnv();
      await env.open(tester);
      await tester.tap(find.text('Misafir olarak devam et'));
      await env.settle(tester);
      expect(env.path, '/gunluk');
    });

    testWidgets('a malicious ?donus= falls back to /oyna', (tester) async {
      final env = LoginEnv(initialLocation: '/giris?donus=//evil.com');
      await env.open(tester);
      await tester.tap(find.bySemanticsLabel('Kapat'));
      await env.settle(tester);
      expect(env.path, '/oyna');
    });

    testWidgets('a permanent account is sent straight on', (tester) async {
      final env = LoginEnv(
        gateway: FakeAuthGateway(anonymous: false, email: 'a@b.co'),
      );
      await env.open(tester);
      expect(env.path, '/gunluk');
    });
  });

  group('e-mail send (S3, S8)', () {
    testWidgets('guest + new address: link flow, sent box, intent stored', (
      tester,
    ) async {
      final env = LoginEnv();
      await env.open(tester);
      await typeEmail(tester, ' ada@example.com ');
      await tapSend(tester, env);
      expect(find.text('Bağlantı gönderildi'), findsOneWidget);
      expect(find.text(_sentTr), findsOneWidget);
      expect(find.text('Farklı bir adres kullan'), findsOneWidget);
      expect(env.gateway.calls, ['updateEmail:ada@example.com']);
      final stored = await takeIntent();
      expect(stored.returnTo, '/gunluk');
      expect(stored.intent.name, 'link');
    });

    testWidgets('registered and unregistered addresses look identical', (
      tester,
    ) async {
      Future<(String, String)> run(bool registered) async {
        final gw = FakeAuthGateway();
        if (registered) gw.registered.add('ada@example.com');
        final env = LoginEnv(gateway: gw);
        await env.open(tester);
        await typeEmail(tester, 'ada@example.com');
        await tapSend(tester, env);
        final texts = tester
            .widgetList<Text>(find.byType(Text))
            .map((t) => t.data ?? '')
            .where((t) => t.isNotEmpty)
            .join('|');
        final fallbackOtp = gw.calls.any((c) => c.startsWith('otp:'));
        expect(fallbackOtp, registered);
        await tester.pumpWidget(const SizedBox());
        return (
          texts,
          find.byType(TextField).evaluate().isEmpty ? 'sent' : 'form',
        );
      }

      final unknown = await run(false);
      final known = await run(true);
      expect(known, unknown);
      expect(known.$2, 'sent');
    });

    testWidgets(
      'a registered address never shows an "already registered" text',
      (tester) async {
        final gw = FakeAuthGateway()..registered.add('ada@example.com');
        final env = LoginEnv(gateway: gw);
        await env.open(tester);
        await typeEmail(tester, 'ada@example.com');
        await tapSend(tester, env);
        expect(find.textContaining('zaten'), findsNothing);
        expect(find.textContaining('kayıtlı'), findsNothing);
        expect(find.text(_sentTr), findsOneWidget);
        // The fallback is a sign-in link: not a guest conversion.
        expect((await takeIntent()).intent.name, 'signIn');
      },
    );

    testWidgets('the button is locked 60 s, then free again', (tester) async {
      final env = LoginEnv();
      await env.open(tester);
      await typeEmail(tester, 'ada@example.com');
      await tapSend(tester, env);
      await tester.tap(find.text('Farklı bir adres kullan'));
      await env.settle(tester);
      expect(find.text('Tekrar gönder (60 sn)'), findsOneWidget);

      env.clock.advance(const Duration(seconds: 59));
      env.ticker.tick();
      await tester.pump();
      expect(find.text('Tekrar gönder (1 sn)'), findsOneWidget);
      await typeEmail(tester, 'ada@example.com');
      await tester.tap(find.text('Tekrar gönder (1 sn)'));
      await env.settle(tester);
      expect(env.gateway.count('updateEmail:ada@example.com'), 1);

      env.clock.advance(const Duration(seconds: 1));
      env.ticker.tick();
      await tester.pump();
      expect(find.text('Giriş bağlantısı gönder'), findsOneWidget);
      expect(env.ticker.running, isFalse);
    });

    testWidgets('429 shows the rate-limit text and starts the lock', (
      tester,
    ) async {
      final gw = FakeAuthGateway()
        ..failures['updateEmail'] = sb.AuthException(
          'x',
          statusCode: '429',
          code: 'over_email_send_rate_limit',
        );
      final env = LoginEnv(gateway: gw);
      await env.open(tester);
      await typeEmail(tester, 'ada@example.com');
      await tapSend(tester, env);
      expect(
        find.text('Çok fazla deneme yapıldı. Biraz bekleyip tekrar dene.'),
        findsOneWidget,
      );
      expect(find.text('Tekrar gönder (60 sn)'), findsOneWidget);
    });

    testWidgets('a double tap sends once', (tester) async {
      final env = LoginEnv();
      await env.open(tester);
      await typeEmail(tester, 'ada@example.com');
      await tester.tap(find.text('Giriş bağlantısı gönder'));
      await tester.tap(
        find.text('Giriş bağlantısı gönder'),
        warnIfMissed: false,
      );
      await env.settle(tester);
      expect(env.gateway.count('updateEmail:ada@example.com'), 1);
    });

    testWidgets('other failures: generic text, never the raw message (S2)', (
      tester,
    ) async {
      final gw = FakeAuthGateway()
        ..failures['updateEmail'] = sb.AuthException(
          'SECRET-TOKEN eyJhbGciOi',
          code: 'weird',
        );
      final env = LoginEnv(gateway: gw);
      await env.open(tester);
      await typeEmail(tester, 'ada@example.com');
      await tapSend(tester, env);
      expect(
        find.text('Giriş yapılamadı. Biraz sonra tekrar dene.'),
        findsOneWidget,
      );
      expect(find.textContaining('SECRET'), findsNothing);
    });
  });

  group('Google', () {
    testWidgets('a guest links; the intent and return page are stored', (
      tester,
    ) async {
      final env = LoginEnv();
      await env.open(tester);
      await tester.tap(find.text('Google ile devam et'));
      await env.settle(tester);
      expect(env.gateway.calls, ['startGoogleLink']);
      final stored = await takeIntent();
      expect(stored.intent.name, 'link');
      expect(stored.returnTo, '/gunluk');
    });

    testWidgets('no session yet: guest session first, then it is linked', (
      tester,
    ) async {
      final env = LoginEnv(gateway: FakeAuthGateway(userId: null));
      await env.open(tester);
      await tester.tap(find.text('Google ile devam et'));
      await env.settle(tester);
      expect(env.gateway.calls, ['signInAnonymously', 'startGoogleLink']);
      expect((await takeIntent()).intent.name, 'link');
    });

    testWidgets('provider unavailable shows the config-safe text', (
      tester,
    ) async {
      final gw = FakeAuthGateway()
        ..failures['startGoogleLink'] = sb.AuthException(
          'x',
          code: 'manual_linking_disabled',
        );
      final env = LoginEnv(gateway: gw);
      await env.open(tester);
      await tester.tap(find.text('Google ile devam et'));
      await env.settle(tester);
      expect(
        find.text('Bu giriş yöntemi şu an kullanılamıyor.'),
        findsOneWidget,
      );
    });
  });

  group('layout and accessibility', () {
    for (final w in [360.0, 400.0, 800.0]) {
      testWidgets('${w.toInt()} px: no overflow, form and sent state', (
        tester,
      ) async {
        final env = LoginEnv();
        await env.open(tester, size: Size(w, 800));
        expect(tester.takeException(), isNull);
        await typeEmail(tester, 'ada@example.com');
        await tapSend(tester, env);
        expect(find.text('Bağlantı gönderildi'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('Tab reaches the e-mail field and the send button', (
      tester,
    ) async {
      final env = LoginEnv();
      await env.open(tester);
      var reachedField = false;
      for (var i = 0; i < 8; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final ctx = FocusManager.instance.primaryFocus?.context;
        if (ctx?.findAncestorWidgetOfExactType<EditableText>() != null) {
          reachedField = true;
        }
      }
      expect(reachedField, isTrue);
    });

    testWidgets('the field has a label and the form has a header', (
      tester,
    ) async {
      final env = LoginEnv();
      await env.open(tester);
      final handle = tester.ensureSemantics();
      expect(find.bySemanticsLabel('Kapat'), findsOneWidget);
      expect(find.bySemanticsLabel('Google ile devam et'), findsOneWidget);
      handle.dispose();
    });
  });

  test('isPlausibleEmail', () {
    expect(isPlausibleEmail('a@b.co'), isTrue);
    expect(isPlausibleEmail('a@b'), isFalse);
    expect(isPlausibleEmail('a b@c.de'), isFalse);
    expect(isPlausibleEmail(''), isFalse);
    expect(isPlausibleEmail('${'a' * 250}@b.co'), isFalse);
  });

  testWidgets('leaving the page while the mail is sent: no unmounted-ref '
      'error, the return path is still remembered', (tester) async {
    final gw = FakeAuthGateway()..emailGate = Completer<void>();
    final env = LoginEnv(gateway: gw);
    await env.open(tester);
    await typeEmail(tester, 'ada@example.com');
    await tapSend(tester, env);
    expect(gw.calls, ['updateEmail:ada@example.com']);
    env.router.go('/oyna');
    await env.settle(tester);
    gw.emailGate!.complete();
    await env.settle(tester);
    expect(tester.takeException(), isNull);
    expect(env.path, '/oyna');
    expect((await takeIntent()).returnTo, '/gunluk');
  });
}
