import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/auth/auth_gateway.dart';
import 'package:histoguessr/core/auth/login_intent_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const storage = LoginIntentStorage();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('saves, reads once and removes', () async {
    await storage.save(
      const LoginIntentRecord(intent: LoginIntent.link, returnTo: '/gunluk'),
    );
    final first = await storage.take();
    expect(first.intent, LoginIntent.link);
    expect(first.returnTo, '/gunluk');
    final second = await storage.take();
    expect(second.intent, LoginIntent.signIn);
    expect(second.returnTo, '/oyna');
  });

  test('a malicious return path is sanitised on save and on read', () async {
    await storage.save(
      const LoginIntentRecord(
        intent: LoginIntent.signIn,
        returnTo: '//evil.com',
      ),
    );
    expect((await storage.take()).returnTo, '/oyna');

    SharedPreferences.setMockInitialValues({
      LoginIntentStorage.key: '{"intent":"link","returnTo":"http://evil.com"}',
    });
    final r = await storage.take();
    expect(r.returnTo, '/oyna');
    expect(r.intent, LoginIntent.link);
  });

  test('a broken record gives the defaults', () async {
    for (final raw in ['not json', '[]', '{"intent":5,"returnTo":7}', '']) {
      SharedPreferences.setMockInitialValues({LoginIntentStorage.key: raw});
      final r = await storage.take();
      expect(r.intent, LoginIntent.signIn, reason: raw);
      expect(r.returnTo, '/oyna', reason: raw);
    }
  });

  test('Supabase auth options: PKCE and no automatic URL handling (S6)', () {
    final options = buildAuthOptions();
    expect(options.authFlowType.name, 'pkce');
    expect(options.detectSessionInUri, isFalse);
  });
}
