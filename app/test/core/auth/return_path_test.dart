import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/auth/return_path.dart';

void main() {
  group('sanitizeReturnPath (S1)', () {
    test('accepts the known app paths', () {
      expect(sanitizeReturnPath('/oyna'), '/oyna');
      expect(sanitizeReturnPath('/gunluk'), '/gunluk');
      expect(sanitizeReturnPath('/admin'), '/admin');
      expect(sanitizeReturnPath('/admin/gorsel/yeni'), '/admin/gorsel/yeni');
      expect(
        sanitizeReturnPath(
          '/admin/gorsel/0b8c1f3e-1111-4222-8333-444455556666?x=1',
        ),
        '/admin/gorsel/0b8c1f3e-1111-4222-8333-444455556666',
      );
      expect(sanitizeReturnPath('/oyun/abc-123'), '/oyun/abc-123');
      expect(
        sanitizeReturnPath('/oyun/0b9d2a4e-1c3f-4d5a-8e7b-123456789abc'),
        '/oyun/0b9d2a4e-1c3f-4d5a-8e7b-123456789abc',
      );
    });

    test('drops query and fragment, keeps only the path', () {
      expect(sanitizeReturnPath('/gunluk?x=1'), '/gunluk');
      expect(sanitizeReturnPath('/oyna#frag'), '/oyna');
      expect(sanitizeReturnPath('/admin?x=1'), '/admin');
      expect(sanitizeReturnPath('/admin#x'), '/admin');
      expect(sanitizeReturnPath('/oyun/abc?next=http://evil.com'), '/oyun/abc');
    });

    test('malicious and malformed values fall back to /oyna', () {
      const bad = <String?>[
        null,
        '',
        'http://evil.com',
        'https://evil.com/oyna',
        '//evil.com',
        '//evil.com/oyna',
        r'/\evil.com',
        r'/\/evil.com',
        r'\\evil.com',
        '/admin/mfa',
        '/admin/gorsel',
        '/admin/gorsel/',
        '/admin/gorsel/abc',
        '/admin/gorsel/YENI',
        '/admin/gorsel/yeni/x',
        '/admin/gorsel/../mfa',
        '/admin/gorsel/0b8c1f3e-1111-4222-8333-444455556666/x',
        '/admin/gorsel/0B8C1F3E-1111-4222-8333-444455556666',
        '/admin/',
        '/admin/../oyna',
        '/adminx',
        '//admin',
        '/%61dmin',
        'javascript:alert(1)',
        'JaVaScRiPt:alert(1)',
        'data:text/html,hi',
        '%2F%2Fevil.com',
        '/%2Fevil.com',
        '/%5Cevil.com',
        '/oyna%0d%0aSet-Cookie:x=1',
        '/oyna\r\nX: y',
        '/oyna x',
        ' /oyna',
        '/oyun/../../x',
        '/oyun/',
        '/oyun/a/b',
        '/oyun/abc%2f..',
        '/bilinmeyen',
        '/',
        'oyna',
        '/giris',
        '/giris?donus=/oyna',
        '/giris/donus',
        '/OYNA',
      ];
      for (final v in bad) {
        expect(sanitizeReturnPath(v), defaultReturnPath, reason: '$v');
      }
    });

    test('very long values fall back', () {
      expect(sanitizeReturnPath('/oyun/${'a' * 300}'), defaultReturnPath);
      expect(sanitizeReturnPath('/oyun/${'a' * 65}'), defaultReturnPath);
    });

    test('result is always an app path starting with a single slash', () {
      for (final v in ['/oyna', '/gunluk', '/oyun/x', '//evil.com', 'x']) {
        final r = sanitizeReturnPath(v);
        expect(r.startsWith('/'), isTrue);
        expect(r.startsWith('//'), isFalse);
        expect(Uri.parse(r).hasAuthority, isFalse);
        expect(Uri.parse(r).hasScheme, isFalse);
      }
    });
  });

  group('loginLocation', () {
    test('encodes a safe path and sanitises first', () {
      expect(loginLocation('/oyun/abc'), '/giris?donus=%2Foyun%2Fabc');
      expect(loginLocation('//evil.com'), '/giris?donus=%2Foyna');
      final back = Uri.parse(loginLocation('/gunluk')).queryParameters['donus'];
      expect(back, '/gunluk');
    });
  });

  group('hasAuthParams', () {
    test('detects code, error and fragment parameters', () {
      expect(
        hasAuthParams(Uri.parse('https://a.test/giris/donus?code=x')),
        true,
      );
      expect(
        hasAuthParams(Uri.parse('https://a.test/giris/donus?error=denied')),
        true,
      );
      expect(
        hasAuthParams(Uri.parse('https://a.test/giris/donus#error_code=1')),
        true,
      );
      expect(hasAuthParams(Uri.parse('https://a.test/giris/donus')), false);
      expect(hasAuthParams(Uri.parse('https://a.test/giris/donus?x=1')), false);
    });
  });
}
