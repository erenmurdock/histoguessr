import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/auth/auth_gateway.dart';

class _FakeAuth implements AuthGateway {
  _FakeAuth({this.userId, this.fail = false});

  String? userId;
  bool fail;
  int signIns = 0;

  @override
  String? get currentUserId => userId;

  @override
  bool get isAnonymous => true;

  @override
  Future<void> signInAnonymously({String? captchaToken}) async {
    signIns++;
    if (fail) throw StateError('boom');
    userId = '12345678-aaaa-bbbb-cccc-000000000000';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  test('signs in anonymously when there is no session', () async {
    final auth = _FakeAuth();
    final s = await ensureSession(auth);
    expect(auth.signIns, 1);
    expect(s.shortId, '12345678');
    expect(s.isAnonymous, isTrue);
  });

  test('does not sign in when a session exists', () async {
    final auth = _FakeAuth(userId: 'abcdefgh-1');
    final s = await ensureSession(auth);
    expect(auth.signIns, 0);
    expect(s.shortId, 'abcdefgh');
  });

  test('wraps sign-in failures', () {
    expect(ensureSession(_FakeAuth(fail: true)), throwsA(isA<AuthFailure>()));
  });
}
