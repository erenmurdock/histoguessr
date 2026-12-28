@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/room/room_test_env.dart';
import '../helpers/golden_helpers.dart';

/// Friends' rooms (A13.5, designs Giris, Main, TGiris, TLobi): the entry page
/// and the lobby as its owner, as another player and with ten people.
/// Desktop 1536×730, phone 390×844.
/// Regenerate ONLY this file:
/// `flutter test --update-goldens test/goldens/room_golden_test.dart`.
void main() {
  setUpAll(loadGoldenFonts);

  /// The people of the design. [me] sits on seat 1 (owner) or 6.
  void people(RoomEnv env, {required bool owner}) {
    final s = env.server;
    void add(String name, int avatar, {bool ready = true, bool guest = false}) {
      s.enter(name, name: name, avatarId: avatar, ready: ready, guest: guest);
    }

    add('Defne', 4);
    add('Kaan', 2);
    add('Zeynep', 9);
    add('Mert', 11, ready: false);
    if (owner) add('Elif', 7);
  }

  Future<void> shot(WidgetTester tester, String name) async {
    await precacheImages(tester);
    await tester.pump(const Duration(milliseconds: 400));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('$name.png'));
  }

  for (final (kind, size) in const [
    ('desktop', Size(1536, 730)),
    ('phone', Size(390, 844)),
  ]) {
    testWidgets('room_entry_$kind', (tester) async {
      final env = RoomEnv(location: '/oda');
      await env.open(tester, size: size);
      await tester.enterText(key('room-code-field'), 'k7m');
      await env.run(tester);
      await shot(tester, 'room_entry_$kind');
    });

    testWidgets('room_lobby_owner_$kind', (tester) async {
      final env = RoomEnv(user: 'owner');
      people(env, owner: true);
      env.server.enter('g', name: 'Kâşif 4821', avatarId: 10, ready: true);
      env.server.enter('Can', name: 'Can', avatarId: 1, guest: false);
      await env.open(tester, size: size);
      // Everybody but Can still asks.
      for (var i = 0; i < 9; i++) {
        for (final who in ['Defne', 'Kaan', 'Zeynep', 'Mert', 'Elif', 'g']) {
          env.server.seen(who);
        }
        await env.run(tester, const Duration(seconds: 3));
      }
      await shot(tester, 'room_lobby_owner_$kind');
    });

    testWidgets('room_lobby_player_$kind', (tester) async {
      final env = RoomEnv();
      people(env, owner: false);
      await env.open(tester, size: size);
      await shot(tester, 'room_lobby_player_$kind');
    });

    testWidgets('room_lobby_ten_$kind', (tester) async {
      final env = RoomEnv(guest: false);
      people(env, owner: false);
      env.server
        ..enter('l', name: 'Büyükanne Şükriye H.', avatarId: 12)
        ..enter('m', name: 'WWWWWWWWWWWWWWWWWWWW', avatarId: 3, ready: true)
        ..enter('n', name: 'Ada', avatarId: 8, guest: false)
        ..enter('o', name: 'Kâşif 0042', avatarId: 6);
      await env.open(tester, size: size);
      await shot(tester, 'room_lobby_ten_$kind');
    });
  }
}
