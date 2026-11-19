@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/login/login_test_env.dart';
import '../helpers/golden_helpers.dart';

/// Login page (A7.1a) at 1440×900: the form and the "link sent" state.
/// Regenerate ONLY this file:
/// `flutter test --update-goldens test/goldens/login_golden_test.dart`.
void main() {
  setUpAll(loadGoldenFonts);

  testWidgets('login_form', (tester) async {
    final env = LoginEnv();
    await env.open(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('login_form.png'),
    );
  });

  testWidgets('login_sent', (tester) async {
    final env = LoginEnv();
    await env.open(tester);
    await tester.enterText(find.byType(TextField), 'ada@example.com');
    await tester.tap(find.text('Giriş bağlantısı gönder'));
    await env.settle(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('login_sent.png'),
    );
  });
}
