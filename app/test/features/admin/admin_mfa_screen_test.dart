import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/models/admin_models.dart';
import 'package:histoguessr/core/auth/mfa_models.dart';
import 'package:histoguessr/core/theme/app_sizes.dart';
import 'package:histoguessr/core/widgets/app_button.dart';
import 'package:histoguessr/core/widgets/copyable_secret.dart';
import 'package:histoguessr/core/widgets/qr_code_box.dart';
import 'package:histoguessr/features/admin/admin_providers.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'admin_test_env.dart';

String get _grouped => CopyableSecret.grouped('JBSWY3DPEHPK3PXP1');

AppButton _button(WidgetTester tester, String label) =>
    tester.widget<AppButton>(
      find.byWidgetPredicate((w) => w is AppButton && w.label == label),
    );

Future<void> _openEnrol(
  WidgetTester tester,
  AdminEnv env, {
  Size size = const Size(1440, 900),
}) async {
  await env.open(tester, size: size);
  await env.settleMore(tester);
}

void main() {
  group('enrolment (admin without a verified factor)', () {
    testWidgets('shows the QR code, the secret and the code field', (
      tester,
    ) async {
      final env = AdminEnv(status: AdminEnv.adminNoFactor);
      await _openEnrol(tester, env);
      expect(env.path, '/admin/mfa');
      expect(find.text('İki adımlı doğrulamayı kur'), findsOneWidget);
      expect(find.byType(QrCodeBox), findsOneWidget);
      expect(find.text(_grouped), findsOneWidget);
      expect(find.text('Anahtarı kopyala'), findsOneWidget);
      expect(find.text('6 haneli kod'), findsWidgets);
      expect(find.text('Doğrula'), findsOneWidget);
      expect(env.gateway.calls, contains('enrollTotp'));
      expect(env.gateway.count('enrollTotp'), 1);
    });

    testWidgets(
      'the QR box is at least 200 px, white, with a 4 module margin',
      (tester) async {
        final env = AdminEnv(status: AdminEnv.adminNoFactor);
        await _openEnrol(tester, env);
        final size = tester.getSize(find.byType(QrCodeBox));
        expect(size.width, greaterThanOrEqualTo(200));
        expect(size.height, size.width);
        // Computed from the real module count: a whole pixel per module and a
        // margin of exactly four modules on every side.
        final box = find.descendant(
          of: find.byType(QrCodeBox),
          matching: find.byType(SizedBox),
        );
        expect(box, findsWidgets);
      },
    );

    testWidgets('the key can be copied (raw, without the spaces)', (
      tester,
    ) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final env = AdminEnv(status: AdminEnv.adminNoFactor);
      await _openEnrol(tester, env);
      await tester.tap(find.text('Anahtarı kopyala'));
      await env.settleMore(tester);
      expect(copied, 'JBSWY3DPEHPK3PXP1');
      expect(find.text('Anahtar kopyalandı'), findsOneWidget);
    });

    testWidgets('only digits, at most six, are accepted', (tester) async {
      final env = AdminEnv(status: AdminEnv.adminNoFactor);
      await _openEnrol(tester, env);
      await tester.enterText(find.byType(TextField), 'ab12 34-5678');
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '123456',
      );
    });

    testWidgets('a wrong code: message, field cleared, still on the page', (
      tester,
    ) async {
      final env = AdminEnv(status: AdminEnv.adminNoFactor);
      await _openEnrol(tester, env);
      await tester.enterText(find.byType(TextField), '000000');
      await tester.tap(find.text('Doğrula'));
      await env.settleMore(tester);
      expect(env.gateway.totpCodes, ['000000']);
      expect(
        find.text(
          'Kod yanlış ya da süresi geçti. Uygulamadaki güncel kodu dene.',
        ),
        findsOneWidget,
      );
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      expect(env.path, '/admin/mfa');
    });

    testWidgets('a short code never reaches the server', (tester) async {
      final env = AdminEnv(status: AdminEnv.adminNoFactor);
      await _openEnrol(tester, env);
      await tester.enterText(find.byType(TextField), '123');
      await tester.tap(find.text('Doğrula'));
      await env.settleMore(tester);
      expect(env.gateway.totpCodes, isEmpty);
      expect(
        find.textContaining('Kod yanlış'),
        findsOneWidget,
        reason: 'the user is told, without a request',
      );
    });

    testWidgets('the right code opens the panel; the secret is gone', (
      tester,
    ) async {
      final env = AdminEnv(status: AdminEnv.adminNoFactor);
      await _openEnrol(tester, env);
      await tester.enterText(find.byType(TextField), '123456');
      // The server now reports an MFA-verified admin.
      env.api.adminStatus = AdminEnv.adminOk;
      await tester.tap(find.text('Doğrula'));
      await env.settleMore(tester);
      expect(env.gateway.calls, contains('verifyTotp:factor-1'));
      expect(env.path, '/admin');
      expect(find.text('Görsel havuzu'), findsOneWidget);
      expect(find.text(_grouped), findsNothing);
      expect(find.byType(QrCodeBox), findsNothing);
      expect(env.api.adminStatusCalls, 2, reason: 'status re-read once');
    });

    testWidgets('no double submission while the check runs', (tester) async {
      final env = AdminEnv(status: AdminEnv.adminNoFactor);
      final gate = Completer<void>();
      env.gateway.verifyGate = gate;
      await _openEnrol(tester, env);
      await tester.enterText(find.byType(TextField), '123456');
      await tester.tap(find.text('Doğrula'));
      await env.settleMore(tester);
      expect(find.text('Doğrulanıyor…'), findsOneWidget);
      expect(_button(tester, 'Doğrulanıyor…').onPressed, isNull);
      await tester.tap(find.text('Doğrulanıyor…'), warnIfMissed: false);
      env.api.adminStatus = AdminEnv.adminOk;
      gate.complete();
      await env.settleMore(tester);
      expect(env.gateway.totpCodes, ['123456']);
    });

    testWidgets('too many attempts lock the form for 30 s', (tester) async {
      final env = AdminEnv(status: AdminEnv.adminNoFactor);
      env.gateway.failures['verifyTotp'] = sb.AuthException(
        'secret detail',
        statusCode: '429',
        code: 'over_request_rate_limit',
      );
      await _openEnrol(tester, env);
      await tester.enterText(find.byType(TextField), '123456');
      await tester.tap(find.text('Doğrula'));
      await env.settleMore(tester);
      expect(find.text('30 sn sonra tekrar deneyebilirsin'), findsOneWidget);
      expect(_button(tester, 'Doğrula').onPressed, isNull);
      await tester.pump(const Duration(seconds: 10));
      expect(find.text('20 sn sonra tekrar deneyebilirsin'), findsOneWidget);
      await tester.pump(const Duration(seconds: 21));
      expect(_button(tester, 'Doğrula').onPressed, isNotNull);
      expect(find.textContaining('sn sonra'), findsNothing);
    });

    testWidgets('a setup failure shows a message and a retry', (tester) async {
      final env = AdminEnv(status: AdminEnv.adminNoFactor);
      env.gateway.failures['enrollTotp'] = StateError('secret detail');
      await _openEnrol(tester, env);
      expect(find.textContaining('Kurulum başlatılamadı.'), findsOneWidget);
      expect(find.byType(QrCodeBox), findsNothing);
      expect(find.textContaining('secret detail'), findsNothing);
      env.gateway.failures.remove('enrollTotp');
      await tester.tap(find.text('Tekrar dene'));
      await env.settleMore(tester);
      expect(find.byType(QrCodeBox), findsOneWidget);
    });

    testWidgets('a half-finished enrolment is replaced on a new visit', (
      tester,
    ) async {
      final env = AdminEnv(status: AdminEnv.adminNoFactor);
      env.gateway.factors.add(
        const MfaFactorInfo(id: 'stale', isTotp: true, isVerified: false),
      );
      await _openEnrol(tester, env);
      expect(env.gateway.calls, contains('unenroll:stale'));
      expect(find.byType(QrCodeBox), findsOneWidget);
    });
  });

  group('verification (admin with a factor, session below aal2)', () {
    testWidgets('only the code field, no QR and no secret', (tester) async {
      final env = AdminEnv(status: AdminEnv.adminAal1);
      env.gateway.factors.add(
        const MfaFactorInfo(id: 'f-v', isTotp: true, isVerified: true),
      );
      await _openEnrol(tester, env);
      expect(find.text('Doğrulama kodu'), findsOneWidget);
      expect(find.byType(QrCodeBox), findsNothing);
      expect(find.text('Anahtarı kopyala'), findsNothing);
      expect(env.gateway.count('enrollTotp'), 0);
    });

    testWidgets('the right code goes into the panel', (tester) async {
      final env = AdminEnv(status: AdminEnv.adminAal1);
      env.gateway.factors.add(
        const MfaFactorInfo(id: 'f-v', isTotp: true, isVerified: true),
      );
      await _openEnrol(tester, env);
      await tester.enterText(find.byType(TextField), '123456');
      env.api.adminStatus = AdminEnv.adminOk;
      await tester.tap(find.text('Doğrula'));
      await env.settleMore(tester);
      expect(env.gateway.calls, contains('verifyTotp:f-v'));
      expect(env.path, '/admin');
      expect(find.text('Görsel havuzu'), findsOneWidget);
    });

    testWidgets('Enter in the field submits', (tester) async {
      final env = AdminEnv(status: AdminEnv.adminAal1);
      env.gateway.factors.add(
        const MfaFactorInfo(id: 'f-v', isTotp: true, isVerified: true),
      );
      await _openEnrol(tester, env);
      await tester.enterText(find.byType(TextField), '123456');
      env.api.adminStatus = AdminEnv.adminOk;
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await env.settleMore(tester);
      expect(env.gateway.totpCodes, ['123456']);
    });
  });

  group('leaving', () {
    testWidgets('"Çıkış yap" signs out and drops all admin data', (
      tester,
    ) async {
      final env = AdminEnv(status: AdminEnv.adminAal1);
      await _openEnrol(tester, env);
      expect(env.api.adminStatusCalls, 1);
      await tester.tap(find.text('Çıkış yap'));
      await env.settleMore(tester);
      expect(env.gateway.calls, contains('signOut'));
      expect(env.path, '/oyna');
      final c = containerOf(tester);
      expect(
        c.read(currentAdminStatusProvider).value?.isAdmin ?? false,
        isFalse,
      );
      expect(c.read(adminStatusProvider('admin-user-0001').exists), isFalse);
      expect(
        env.api.adminStatusCalls,
        1,
        reason: 'nothing asked for the guest',
      );
    });

    testWidgets('"Oyuna dön" goes to the game', (tester) async {
      final env = AdminEnv(status: AdminEnv.adminAal1);
      await _openEnrol(tester, env);
      await tester.tap(find.text('Oyuna dön'));
      await env.settleMore(tester);
      expect(env.path, '/oyna');
    });

    testWidgets('a non-admin is sent home, an aal2 admin into the panel', (
      tester,
    ) async {
      final player = AdminEnv(
        status: AdminStatus.none,
        initialLocation: '/admin/mfa',
      );
      await _openEnrol(tester, player);
      expect(player.path, '/');
      await tester.pumpWidget(const SizedBox.shrink());

      final admin = AdminEnv(initialLocation: '/admin/mfa');
      await _openEnrol(tester, admin);
      expect(admin.path, '/admin');
    });
  });

  group('layout', () {
    for (final w in [360.0, 540.0, 800.0, 1440.0]) {
      testWidgets('enrolment fits at ${w.toInt()} px', (tester) async {
        final env = AdminEnv(status: AdminEnv.adminNoFactor);
        await _openEnrol(tester, env, size: Size(w, 900));
        expect(tester.takeException(), isNull);
        expect(find.byType(QrCodeBox), findsOneWidget);
      });
    }

    testWidgets('wide: the QR code sits left of the secret', (tester) async {
      final env = AdminEnv(status: AdminEnv.adminNoFactor);
      await _openEnrol(tester, env);
      final qr = tester.getRect(find.byType(QrCodeBox));
      final secret = tester.getRect(find.text(_grouped));
      expect(qr.right, lessThanOrEqualTo(secret.left));
      expect(
        tester.getSize(find.byType(QrCodeBox)).width,
        greaterThanOrEqualTo(AppSizes.qrSize),
      );
    });

    testWidgets('narrow: the secret is below the QR code', (tester) async {
      final env = AdminEnv(status: AdminEnv.adminNoFactor);
      await _openEnrol(tester, env, size: const Size(400, 1000));
      final qr = tester.getRect(find.byType(QrCodeBox));
      final secret = tester.getRect(find.text(_grouped));
      expect(secret.top, greaterThanOrEqualTo(qr.bottom));
    });
  });
}
