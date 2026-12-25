@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/login/login_test_env.dart';
import '../helpers/golden_helpers.dart';

/// Login page (A7.1a) at 1536×730: the form and the "link sent" state;
/// the phone form.
/// Regenerate ONLY this file:
/// `flutter test --update-goldens test/goldens/login_golden_test.dart`.
void main() {
  setUpAll(loadGoldenFonts);

  testWidgets('login_form', (tester) async {
    final env = LoginEnv();
    await env.open(tester, size: const Size(1536, 730));
    await precacheImages(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('login_form.png'),
    );
  });

  testWidgets('login_phone', (tester) async {
    await LoginEnv().open(tester, size: const Size(390, 844));
    await precacheImages(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('login_phone.png'),
    );
  });

  testWidgets('login_sent', (tester) async {
    final env = LoginEnv();
    await env.open(tester, size: const Size(1536, 730));
    await precacheImages(tester);
    await tester.enterText(find.byType(TextField), 'ada@example.com');
    await tester.tap(find.text('Giriş bağlantısı gönder'));
    await env.settle(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('login_sent.png'),
    );
  });
}
