import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/auth/merge_ticket_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _token = 'cd' * 32;

void main() {
  const storage = MergeTicketStorage();
  final now = DateTime.utc(2026, 11, 19, 12);

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('save then take returns it once', () async {
    await storage.save(MergeTicket(token: _token, createdAt: now));
    final t = await storage.take(now.add(const Duration(minutes: 5)));
    expect(t?.token, _token);
    expect(await storage.take(now), isNull);
  });

  test('a newer ticket replaces the older one', () async {
    await storage.save(MergeTicket(token: _token, createdAt: now));
    await storage.save(MergeTicket(token: 'ef' * 32, createdAt: now));
    expect((await storage.take(now))?.token, 'ef' * 32);
  });

  test('30 minutes old: ignored and removed', () async {
    await storage.save(MergeTicket(token: _token, createdAt: now));
    expect(await storage.take(now.add(const Duration(minutes: 30))), isNull);
    expect(await storage.take(now), isNull);
  });

  test('a broken or malformed record gives null and is removed', () async {
    for (final raw in [
      'not json',
      '{"token":"short","createdAt":1}',
      '{"token":"${_token.toUpperCase()}","createdAt":1}',
      '[]',
    ]) {
      SharedPreferences.setMockInitialValues({MergeTicketStorage.key: raw});
      expect(await storage.take(now), isNull, reason: raw);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(MergeTicketStorage.key), isFalse);
    }
  });

  test('clear removes it', () async {
    await storage.save(MergeTicket(token: _token, createdAt: now));
    await storage.clear();
    expect(await storage.take(now), isNull);
  });
}
