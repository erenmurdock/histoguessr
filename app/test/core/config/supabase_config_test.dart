import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/config/supabase_config.dart';

String _jwt(String role) {
  String enc(Map<String, Object?> m) =>
      base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  return '${enc({'alg': 'HS256'})}.${enc({'role': role})}.sig';
}

void main() {
  const url = 'https://example.supabase.invalid/';

  test('accepts a publishable key and trims the url', () {
    final c = SupabaseConfig.validate(url, 'sb_publishable_abc');
    expect(c.url, 'https://example.supabase.invalid');
    expect(c.publishableKey, 'sb_publishable_abc');
  });

  test('accepts an anon JWT', () {
    expect(() => SupabaseConfig.validate(url, _jwt('anon')), returnsNormally);
  });

  test('rejects sb_secret_ keys without leaking the value', () {
    expect(
      () => SupabaseConfig.validate(url, 'sb_secret_topsecretvalue'),
      throwsA(
        isA<ForbiddenKeyException>().having(
          (e) => e.toString(),
          'message',
          isNot(contains('topsecretvalue')),
        ),
      ),
    );
  });

  test('rejects a service_role JWT', () {
    expect(
      () => SupabaseConfig.validate(url, _jwt('service_role')),
      throwsA(isA<ForbiddenKeyException>()),
    );
  });

  test('rejects missing values and a bad url', () {
    expect(
      () => SupabaseConfig.validate('', 'k'),
      throwsA(isA<SupabaseConfigException>()),
    );
    expect(
      () => SupabaseConfig.validate(url, ''),
      throwsA(isA<SupabaseConfigException>()),
    );
    expect(
      () => SupabaseConfig.validate('not a url', 'k'),
      throwsA(isA<SupabaseConfigException>()),
    );
  });
}
