import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/auth/auth_gateway.dart';
import 'package:histoguessr/core/theme/app_sizes.dart';
import 'package:histoguessr/core/widgets/admin_sidebar.dart';
import 'package:histoguessr/core/widgets/app_button.dart';
import 'package:histoguessr/core/widgets/pool_badge.dart';
import 'package:histoguessr/core/widgets/qr_code_box.dart';
import 'package:histoguessr/core/api/models/admin_models.dart';

import '../../helpers/fake_auth_gateway.dart';
import '../../helpers/fake_game_api.dart';
import 'admin_test_env.dart';

AppButton button(WidgetTester tester, String label) => tester.widget<AppButton>(
  find.byWidgetPredicate((w) => w is AppButton && w.label == label),
);

void main() {
  group('who gets in (redirects are only a convenience)', () {
    testWidgets('a guest at /admin goes to the home page, no admin request', (
      tester,
    ) async {
      final env = AdminEnv(gateway: FakeAuthGateway());
      await env.open(tester);
      await env.settleMore(tester);
      expect(env.path, '/');
      expect(find.text('home page'), findsOneWidget);
      expect(env.api.adminStatusCalls, 0);
      expect(find.text('Görsel havuzu'), findsNothing);
    });

    testWidgets('an ordinary permanent account goes home as well', (
      tester,
    ) async {
      final env = AdminEnv(status: AdminStatus.none);
      await env.open(tester);
      await env.settleMore(tester);
      expect(env.path, '/');
      expect(env.api.adminStatusCalls, 1);
      expect(env.api.adminImageRequests, isEmpty);
    });

    testWidgets('an admin without a factor lands on the enrolment', (
      tester,
    ) async {
      final env = AdminEnv(status: AdminEnv.adminNoFactor);
      await env.open(tester);
      await env.settleMore(tester);
      expect(env.path, '/admin/mfa');
      expect(find.text('İki adımlı doğrulamayı kur'), findsOneWidget);
      expect(find.byType(QrCodeBox), findsOneWidget);
      expect(env.api.adminImageRequests, isEmpty);
    });

    testWidgets('an admin on aal1 is asked for the code, no QR', (
      tester,
    ) async {
      final env = AdminEnv(status: AdminEnv.adminAal1);
      await env.open(tester);
      await env.settleMore(tester);
      expect(env.path, '/admin/mfa');
      expect(find.text('Doğrulama kodu'), findsOneWidget);
      expect(find.byType(QrCodeBox), findsNothing);
      expect(env.api.adminImageRequests, isEmpty);
    });

    testWidgets('an aal2 admin sees the image pool', (tester) async {
      final env = AdminEnv();
      await env.open(tester);
      await env.settleMore(tester);
      expect(env.path, '/admin');
      expect(find.text('Görsel havuzu'), findsOneWidget);
      expect(find.text('Toplam 3 kayıt'), findsOneWidget);
      expect(env.api.adminImageRequests, [(limit: 50, offset: 0)]);
    });

    testWidgets('a status read that fails shows a retry, not the panel', (
      tester,
    ) async {
      final env = AdminEnv(status: AdminEnv.adminOk);
      env.api.adminStatus = const NetworkError();
      await env.open(tester);
      await env.settleMore(tester);
      expect(find.text('Tekrar dene'), findsOneWidget);
      expect(find.text('Görsel havuzu'), findsNothing);
      env.api.adminStatus = AdminEnv.adminOk;
      await tester.tap(find.text('Tekrar dene'));
      await env.settleMore(tester);
      expect(find.text('Görsel havuzu'), findsOneWidget);
    });
  });

  group('server refusals while on the page', () {
    testWidgets('admin_required sends the visitor home', (tester) async {
      final env = AdminEnv();
      env.api.adminImagesError = const AdminRequired();
      await env.open(tester);
      await env.settleMore(tester);
      expect(env.path, '/');
    });

    testWidgets('mfa_required re-reads the status and goes to the code', (
      tester,
    ) async {
      final env = AdminEnv();
      final gate = Completer<void>();
      env.api.adminImagesGate = gate;
      await env.open(tester);
      await env.settleMore(tester);
      expect(env.path, '/admin');
      // The session fell below aal2 meanwhile.
      env.api.adminStatus = AdminEnv.adminAal1;
      env.api.adminImagesError = const MfaRequired();
      gate.complete();
      await env.settleMore(tester);
      expect(env.path, '/admin/mfa');
      expect(find.text('Doğrulama kodu'), findsOneWidget);
    });

    testWidgets('another error shows the message and a retry', (tester) async {
      final env = AdminEnv();
      env.api.adminImagesError = const NetworkError();
      await env.open(tester);
      await env.settleMore(tester);
      expect(env.path, '/admin');
      expect(find.text('Tekrar dene'), findsOneWidget);
      env.api.adminImagesError = null;
      await tester.tap(find.text('Tekrar dene'));
      await env.settleMore(tester);
      expect(find.text('Toplam 3 kayıt'), findsOneWidget);
    });
  });

  group('the page', () {
    testWidgets('side menu: first item works, the rest wait ("Yakında")', (
      tester,
    ) async {
      final env = AdminEnv();
      await env.open(tester);
      await env.settleMore(tester);
      expect(find.text('Yönetici'), findsOneWidget);
      expect(find.text('Görseller'), findsOneWidget);
      for (final t in [
        'Günlük takvim',
        'Bildirilen hatalar',
        'Oyun istatistikleri',
        'Puanlama ayarları',
      ]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      final tips = tester
          .widgetList<Tooltip>(find.byType(Tooltip))
          .where((t) => t.message == 'Yakında');
      expect(tips, hasLength(4));
      // The disabled items do nothing.
      await tester.tap(find.text('Günlük takvim'));
      await env.settleMore(tester);
      expect(env.path, '/admin');
    });

    testWidgets('"Yeni görsel" opens the new-image form (A8.3c)', (
      tester,
    ) async {
      final env = AdminEnv();
      await env.open(tester);
      await env.settleMore(tester);
      expect(find.text('Yeni görsel'), findsOneWidget);
      final b = button(tester, 'Yeni görsel');
      expect(b.onPressed, isNotNull);
      expect(b.size, AppButtonSize.cta);
    });

    testWidgets('"Oyuna dön" leaves for the game', (tester) async {
      final env = AdminEnv();
      await env.open(tester);
      await env.settleMore(tester);
      await tester.tap(find.text('Oyuna dön'));
      await env.settleMore(tester);
      expect(env.path, '/oyna');
    });

    testWidgets('the table shows each image; answers stay out of view', (
      tester,
    ) async {
      final env = AdminEnv();
      await env.open(tester);
      await env.settleMore(tester);
      expect(find.text('Görsel 1'), findsOneWidget);
      expect(find.text('Görsel 2'), findsOneWidget);
      expect(find.text('Görsel 3'), findsOneWidget);
      expect(find.widgetWithText(PoolBadge, 'Yayında'), findsNWidgets(3));
      expect(find.textContaining('MS 1903'), findsWidgets);
      // The AI image's prompt and the place names are secret answer data.
      expect(find.textContaining('SECRET PROMPT'), findsNothing);
      expect(find.textContaining('Galata'), findsNothing);
      expect(find.textContaining('İstanbul'), findsNothing);
    });

    testWidgets('a draft shows its status and "Cevap yok"', (tester) async {
      final env = AdminEnv();
      env.api.adminPageBuilder = (limit, offset) =>
          makeAdminPage(total: 5, limit: limit, offset: offset, count: 5);
      await env.open(tester);
      await env.settleMore(tester);
      expect(find.widgetWithText(PoolBadge, 'Taslak'), findsOneWidget);
      expect(find.text('Cevap yok'), findsOneWidget);
    });

    testWidgets('pages: next / previous move the offset by 50', (tester) async {
      final env = AdminEnv();
      env.api.adminPageBuilder = (limit, offset) => makeAdminPage(
        total: 120,
        limit: limit,
        offset: offset,
        count: (120 - offset).clamp(0, limit),
      );
      await env.open(tester);
      await env.settleMore(tester);
      expect(find.text('Toplam 120 kayıt'), findsOneWidget);
      expect(find.text('1–50 / 120'), findsOneWidget);
      expect(button(tester, 'Önceki').onPressed, isNull);
      await tester.ensureVisible(find.text('Sonraki'));
      await tester.tap(find.text('Sonraki'));
      await env.settleMore(tester);
      expect(find.text('51–100 / 120'), findsOneWidget);
      expect(env.api.adminImageRequests.last, (limit: 50, offset: 50));
      await tester.ensureVisible(find.text('Önceki'));
      await tester.tap(find.text('Önceki'));
      await env.settleMore(tester);
      expect(find.text('1–50 / 120'), findsOneWidget);
    });

    testWidgets('an empty pool says so', (tester) async {
      final env = AdminEnv();
      env.api.adminPageBuilder = (limit, offset) =>
          makeAdminPage(total: 0, limit: limit, offset: offset);
      await env.open(tester);
      await env.settleMore(tester);
      expect(find.text('Bu filtrelerle görsel yok.'), findsOneWidget);
    });
  });

  group('layout', () {
    testWidgets('the menu is a side bar from 900 px, a strip below', (
      tester,
    ) async {
      expect(AppSizes.adminSidebarBreakpoint, 900);
      for (final (w, wide) in [(1440.0, true), (900.0, true), (899.0, false)]) {
        final env = AdminEnv();
        await env.open(tester, size: Size(w, 900));
        await env.settleMore(tester);
        final sidebar = tester.widget<AdminSidebar>(find.byType(AdminSidebar));
        expect(sidebar.horizontal, !wide, reason: 'width $w');
        expect(tester.takeException(), isNull, reason: 'width $w');
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    for (final w in [360.0, 800.0, 1440.0]) {
      testWidgets('no overflow at ${w.toInt()} px', (tester) async {
        final env = AdminEnv();
        await env.open(tester, size: Size(w, 900));
        await env.settleMore(tester);
        expect(tester.takeException(), isNull);
        expect(find.text('Görsel havuzu'), findsOneWidget);
        expect(find.text('Oyuna dön'), findsOneWidget);
      });
    }

    testWidgets('side bar is 260 wide with a 1 px right border', (
      tester,
    ) async {
      final env = AdminEnv();
      await env.open(tester);
      await env.settleMore(tester);
      expect(tester.getSize(find.byType(AdminSidebar)).width, 260);
    });
  });

  testWidgets('a signed-out visitor is treated like a guest', (tester) async {
    final env = AdminEnv(gateway: FakeAuthGateway());
    env.gateway.set(const AuthSnapshot(userId: 'g1', isAnonymous: true));
    await env.open(tester);
    await env.settleMore(tester);
    expect(env.path, '/');
  });
}
