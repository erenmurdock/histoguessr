import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/auth/auth_service.dart';
import 'package:histoguessr/core/auth/login_intent_storage.dart';
import 'package:histoguessr/core/auth/merge_ticket_storage.dart';
import 'package:histoguessr/core/auth/pending_code_storage.dart';
import 'package:histoguessr/core/auth/session_store.dart';
import 'package:histoguessr/core/auth/session_store_stub.dart';
import 'package:histoguessr/core/captcha/captcha_provider.dart';

import '../../helpers/fake_auth_gateway.dart';

final _sent = DateTime.utc(2026, 12, 25, 10);

PendingCode _code({String returnTo = '/gunluk'}) => PendingCode(
  email: 'ada@example.com',
  intent: LoginIntent.link,
  returnTo: returnTo,
  reauth: false,
  sentAt: _sent,
);

class _BlockedStore implements SessionStore {
  @override
  String? read(String key) => throw StateError('blocked');
  @override
  void write(String key, String value) => throw StateError('blocked');
  @override
  void remove(String key) => throw StateError('blocked');
}

void main() {
  late MemorySessionStore tab;
  late PendingCodeStorage storage;
  setUp(() {
    tab = MemorySessionStore();
    storage = PendingCodeStorage(tab);
  });
  String? raw() => tab.read(PendingCodeStorage.key);

  test('comes back as it was, for less than 15 minutes', () {
    storage.save(_code());
    final back = storage.read(_sent.add(const Duration(seconds: 899)))!;
    expect(back.email, 'ada@example.com');
    expect(back.intent, LoginIntent.link);
    expect(back.returnTo, '/gunluk');
    expect(back.reauth, isFalse);
    expect(back.sentAt, _sent);
    expect('$back', isNot(contains('ada')));

    expect(storage.read(_sent.add(const Duration(minutes: 15))), isNull);
    expect(raw(), isNull, reason: 'an old record is removed');
  });

  test('holds exactly these fields: no code', () {
    storage.save(_code());
    expect((jsonDecode(raw()!) as Map).keys, {
      'email',
      'intent',
      'returnTo',
      'reauth',
      'sentAt',
    });
  });

  test('the return path is cleaned again when it is read', () {
    storage.save(_code());
    final json = jsonDecode(raw()!) as Map<String, dynamic>;
    json['returnTo'] = 'https://evil.test/x';
    tab.write(PendingCodeStorage.key, jsonEncode(json));
    expect(storage.read(_sent)!.returnTo, '/oyna');
  });

  test('broken, incomplete and future records are removed', () {
    final good = {
      'email': 'a@b.co',
      'intent': 'link',
      'returnTo': '/oyna',
      'reauth': false,
      'sentAt': _sent.millisecondsSinceEpoch,
    };
    for (final bad in [
      'not json',
      '[]',
      jsonEncode({...good}..remove('email')),
      jsonEncode({...good, 'email': ''}),
      jsonEncode({...good, 'intent': 'other'}),
      jsonEncode({...good, 'sentAt': 'x'}),
      jsonEncode({...good, 'sentAt': _sent.millisecondsSinceEpoch + 60000}),
    ]) {
      tab.write(PendingCodeStorage.key, bad);
      expect(storage.read(_sent), isNull, reason: bad);
      expect(raw(), isNull, reason: bad);
    }
  });

  test('blocked storage never throws', () {
    final blocked = PendingCodeStorage(_BlockedStore());
    blocked.save(_code());
    expect(blocked.read(_sent), isNull);
    blocked.clear();
  });

  test('sign-out removes it', () async {
    storage.save(_code());
    await AuthService(
      FakeAuthGateway(anonymous: false, email: 'a@b.co'),
      const DisabledCaptcha(),
      const MergeTicketStorage(),
      storage,
    ).signOutToGuest();
    expect(raw(), isNull);
  });
}
