@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/map/geo_point.dart';
import 'package:histoguessr/core/map/nearest_place.dart';

import '../features/room/room_game_people.dart';
import '../features/room/room_test_env.dart';
import '../helpers/fake_room_server.dart';
import '../helpers/golden_helpers.dart';

/// A room's game (A13.6, designs Geri, Oyun, Bekle, Sonuc, Bitis and the
/// phone's), with a fake map. Desktop 1536×730, phone 390×844.
/// Regenerate ONLY this file:
/// `flutter test --update-goldens test/goldens/room_game_golden_test.dart`.
void main() {
  setUpAll(loadGoldenFonts);

  Future<void> shot(WidgetTester tester, String name) async {
    await precacheImages(tester);
    // The photo comes up; the cover leaves the map.
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('$name.png'));
  }

  for (final (kind, size) in const [
    ('desktop', Size(1536, 730)),
    ('phone', Size(390, 844)),
  ]) {
    final phone = kind == 'phone';

    Future<(RoomEnv, List<String>)> game(
      WidgetTester tester, {
      int people = 8,
      String user = 'owner',
    }) async {
      final env = RoomEnv(user: user);
      final all = env.seatPeople(people);
      env.map
        ..tapPoint = const GeoPoint(52, 21)
        ..candidates = const [
          PlaceCandidate(
            placeClass: PlaceClass.city,
            point: GeoPoint(52.2, 21),
            localizedNames: {'tr': 'Varşova'},
          ),
        ];
      await env.open(tester, size: size);
      env.server.start();
      await env.run(tester, sec(1));
      return (env, all);
    }

    List<String> not(List<String> all, Set<int> places) => [
      for (final (i, id) in all.indexed)
        if (!places.contains(i)) id,
    ];

    testWidgets('room_countdown_$kind', (tester) async {
      final (env, _) = await game(tester);
      while (key('room-count-board').evaluate().isEmpty) {
        await env.run(tester);
      }
      await shot(tester, 'room_countdown_$kind');
    });

    testWidgets('room_play_$kind', (tester) async {
      final (env, all) = await game(tester);
      await env.run(tester, sec(3));
      env.guesses(all.skip(1).take(3), all);
      env.everybodySeen(all.sublist(0, 7));
      if (!phone) await env.tap(tester, key('fake-map'));
      await env.run(tester, sec(24));
      await shot(tester, 'room_play_$kind');
    });

    testWidgets('room_sent_$kind', (tester) async {
      final (env, all) = await game(tester);
      await env.run(tester, sec(3));
      env.guesses(not(all, {0, 3, 6}), all);
      if (phone) await env.tap(tester, find.text('Nerede?'));
      await env.tap(tester, key('fake-map'));
      await env.tap(tester, key('room-submit'));
      await env.run(tester, sec(30));
      env.server.seen(all[3]);
      await env.run(tester, sec(24));
      await shot(tester, 'room_sent_$kind');
    });

    for (final people in [3, 8, 10]) {
      testWidgets('room_result_${people}_$kind', (tester) async {
        final (env, all) = await game(tester, people: people);
        await env.run(tester, sec(3));
        for (var round = 1; round < 3; round++) {
          env.guesses(all, all);
          await env.run(tester, sec(11));
        }
        env.guesses(not(all, {4}), all);
        env.everybodySeen(all);
        if (people > 4) env.server.leave(all[4]);
        await env.run(tester, sec(6));
        await shot(tester, 'room_result_${people}_$kind');
      });
    }

    for (final (people, user) in [(2, 'me'), (3, 'owner'), (8, 'owner')]) {
      testWidgets('room_finish_${people}_$kind', (tester) async {
        final (env, all) = await game(tester, people: people, user: user);
        await env.run(tester, sec(3));
        for (var round = 1; round < 6; round++) {
          env.guesses(all, all);
          await env.run(tester, sec(11));
        }
        env.everybodySeen(all);
        await env.run(tester, sec(3));
        await shot(tester, 'room_finish_${people}_$kind');
      });
    }
  }
}
