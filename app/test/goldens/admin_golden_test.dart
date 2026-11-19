@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/auth/mfa_models.dart';

import '../features/admin/admin_test_env.dart';
import '../helpers/fake_game_api.dart';
import '../helpers/golden_helpers.dart';

/// Admin panel (A8.1b) at 1440×900: the image pool and the two MFA states.
/// Regenerate ONLY this file:
/// `flutter test --update-goldens test/goldens/admin_golden_test.dart`.
void main() {
  setUpAll(loadGoldenFonts);

  testWidgets('admin_images', (tester) async {
    final env = AdminEnv();
    env.api.adminPageBuilder = (limit, offset) =>
        makeAdminPage(total: 4, limit: limit, offset: offset, count: 4);
    await env.open(tester);
    await env.settleMore(tester);
    expect(find.text('Görsel havuzu'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('admin_images.png'),
    );
  });

  testWidgets('admin_mfa_enroll', (tester) async {
    final env = AdminEnv(status: AdminEnv.adminNoFactor);
    await env.open(tester);
    await env.settleMore(tester);
    expect(find.text('İki adımlı doğrulamayı kur'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('admin_mfa_enroll.png'),
    );
  });

  testWidgets('admin_mfa_verify', (tester) async {
    final env = AdminEnv(status: AdminEnv.adminAal1);
    env.gateway.factors.add(
      const MfaFactorInfo(id: 'f-v', isTotp: true, isVerified: true),
    );
    await env.open(tester);
    await env.settleMore(tester);
    expect(find.text('Doğrulama kodu'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('admin_mfa_verify.png'),
    );
  });
}
