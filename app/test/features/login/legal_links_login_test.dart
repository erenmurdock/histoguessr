import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'login_test_env.dart';
import 'reauth_login_test.dart' show permanentGateway;

const _reauth = '/giris?donus=%2Fprofil&dogrula=1';
const _accept = "Gizlilik Politikası'nı kabul";

Finder link(String name) => find.byKey(ValueKey('legal-link-$name'));

void expectLinksShown(WidgetTester tester) {
  expect(find.textContaining(_accept), findsOneWidget);
  for (final name in ['terms', 'privacy', 'kvkk']) {
    expect(link(name), findsOneWidget, reason: name);
  }
  // The KVKK notice informs; it is not part of the "you accept" sentence.
  final sentence = tester.widget<Text>(find.textContaining(_accept));
  expect(sentence.data, isNot(contains('KVKK')));
  expect(find.text('KVKK aydınlatma metni'), findsOneWidget);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('guest form: links open the static pages in a new tab', (
    tester,
  ) async {
    final env = LoginEnv();
    await env.open(tester);
    expectLinksShown(tester);
    final stay = env.uri.toString();

    await tester.ensureVisible(link('terms'));
    await tester.tap(link('terms'));
    await tester.tap(link('privacy'));
    await tester.ensureVisible(link('kvkk'));
    await tester.pump();
    await tester.tap(link('kvkk'));
    await env.settle(tester);

    expect(env.share.opened.map((u) => u.path), [
      '/kosullar',
      '/gizlilik',
      '/kvkk',
    ]);
    // Same tab, same page, same form: the router never moved.
    expect(env.uri.toString(), stay);
    expect(find.text('Giriş bağlantısı gönder'), findsOneWidget);
  });

  testWidgets('typed e-mail survives opening a legal page', (tester) async {
    final env = LoginEnv();
    await env.open(tester);
    await tester.enterText(find.byType(TextField), 'ada@example.com');
    await tester.ensureVisible(link('terms'));
    await tester.tap(link('terms'));
    await env.settle(tester);
    expect(find.text('ada@example.com'), findsOneWidget);
    expect(env.gateway.calls, isEmpty);
  });

  testWidgets('re-authentication mode (dogrula=1) shows the links', (
    tester,
  ) async {
    final env = LoginEnv(gateway: permanentGateway(), initialLocation: _reauth);
    await env.open(tester);
    expect(find.text('Güvenlik için tekrar giriş yap'), findsOneWidget);
    expectLinksShown(tester);
    await tester.ensureVisible(link('kvkk'));
    await tester.pump();
    await tester.tap(link('kvkk'));
    expect(env.share.opened.single.path, '/kvkk');
    expect(env.path, '/giris');
  });

  testWidgets('"link sent" state shows the links', (tester) async {
    final env = LoginEnv();
    await env.open(tester);
    await tester.enterText(find.byType(TextField), 'ada@example.com');
    await tester.pump();
    await tester.tap(find.text('Giriş bağlantısı gönder'));
    await env.settle(tester);
    expect(find.text('Bağlantı gönderildi'), findsOneWidget);
    expectLinksShown(tester);
  });

  testWidgets('English text', (tester) async {
    final env = LoginEnv(locale: const Locale('en'));
    await env.open(tester);
    expect(link('terms'), findsOneWidget);
    expect(find.text('Terms of Use'), findsOneWidget);
    expect(find.text('Privacy Policy'), findsOneWidget);
    expect(find.text('KVKK privacy notice'), findsOneWidget);
  });

  testWidgets('a refused pop-up changes nothing', (tester) async {
    final env = LoginEnv();
    await env.open(tester);
    env.share.openFails = true;
    await tester.ensureVisible(link('terms'));
    await tester.tap(link('terms'));
    await env.settle(tester);
    expect(tester.takeException(), isNull);
    expect(env.path, '/giris');
  });
}
