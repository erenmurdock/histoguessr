import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/features/room/room_state.dart';

import '../../helpers/fake_room_server.dart';
import '../../helpers/golden_helpers.dart';
import '../../helpers/room_fixtures.dart';
import '../../helpers/tap_target_audit.dart';
import 'room_game_people.dart';
import 'room_layout_test.dart' show longNames;
import 'room_test_env.dart';

const _desktops = [
  Size(1920, 910),
  Size(1536, 730),
  Size(1440, 800),
  Size(1366, 650),
];
const _others = [
  Size(360, 740),
  Size(390, 844),
  Size(844, 390),
  Size(768, 1024),
  Size(1024, 768),
];

/// Lists that may scroll inside; everything else must fit.
const _lists = {'room-ranking', 'room-finish-list', 'wait-card', 'sent-card'};

void main() {
  setUpAll(loadGoldenFonts);

  void sound(WidgetTester tester, String where) {
    expect(tester.takeException(), isNull, reason: where);
    expect(smallTapTargets(tester), isEmpty, reason: where);
    for (final s in tester.stateList<ScrollableState>(
      find.byType(Scrollable),
    )) {
      if (axisDirectionToAxis(s.axisDirection) != Axis.vertical) continue;
      if (s.position.maxScrollExtent == 0) continue;
      bool allowed(Widget w) =>
          w.key is ValueKey<String> &&
          _lists.contains((w.key! as ValueKey<String>).value);
      var inside = false;
      s.context.visitAncestorElements((e) {
        inside = allowed(e.widget);
        return !inside;
      });
      expect(inside, isTrue, reason: '$where: scrolls ${s.widget}');
    }
  }

  for (final size in [..._desktops, ..._others]) {
    for (final (people, locale) in [
      (2, const Locale('tr')),
      (8, const Locale('en')),
      (10, const Locale('tr')),
    ]) {
      final wide = _desktops.contains(size) || size.width == 1024;
      final name = '${size.width.toInt()}x${size.height.toInt()}';
      testWidgets('$name, $people people, $locale', (tester) async {
        final handle = tester.ensureSemantics();
        final env = RoomEnv(user: 'owner', locale: locale);
        final all = env.seatPeople(people, names: [...longNames, ...gameNames]);
        env.server.answers = (_) => {
          'location_label_tr': 'Diyarbakır, Güneydoğu Anadolu, Türkiye',
          'location_label_en': 'Diyarbakır, Southeastern Anatolia, Türkiye',
          'result_title_tr': 'Karaköy rıhtımında bekleyen yolcular ve vapur',
          'result_title_en': 'Passengers waiting at the Karaköy quay',
          'author': 'Bir Fotoğrafçı ve Oğulları Stüdyosu',
          'license': 'CC BY-SA 4.0',
        };
        await env.open(tester, size: size);
        env.server.start();
        await env.run(tester, sec(2));
        if (key('room-count-board').evaluate().isNotEmpty) {
          sound(tester, 'countdown');
        }
        await env.run(tester, sec(3));
        sound(tester, 'play');
        if (wide) {
          await env.tap(tester, key('map-enlarge'));
          sound(tester, 'enlarged map');
          await env.tap(tester, key('map-enlarge'));
        } else {
          await env.tap(
            tester,
            find.text(locale.languageCode == 'tr' ? 'Nerede?' : 'Where?'),
          );
          sound(tester, 'place');
        }
        await env.tap(tester, key('fake-map'));
        if (!wide) {
          await env.tap(tester, key('phone-map-open'));
          sound(tester, 'full map');
          await env.tap(tester, key('phone-map-done'));
        }
        await env.tap(tester, key('room-submit'));
        sound(tester, 'sent');
        env.guesses(all.skip(1).take(people - 2), all);
        await env.run(tester, sec(3));
        sound(tester, 'sent, one left');
        env.guesses(all.skip(people - 1), all);
        await env.run(tester, sec(3));
        expect(key('room-answer'), findsOneWidget);
        sound(tester, 'result');
        for (var round = 2; round <= 5; round++) {
          await env.run(tester, sec(11));
          env.guesses(all, all);
          await env.run(tester, sec(2));
        }
        await env.run(tester, sec(11));
        expect(key('room-winner'), findsOneWidget);
        sound(tester, 'finish');
        await env.tap(tester, key('room-stories'));
        expect(tester.takeException(), isNull);
        expect(smallTapTargets(tester), isEmpty);
        handle.dispose();
      });
    }

    testWidgets('finish alone, ${size.width}x${size.height}', (tester) async {
      final env = RoomEnv(user: 'owner');
      env.seatPeople(1);
      await env.open(tester, size: size);
      env.server.start();
      await env.run(tester, sec(4));
      for (var round = 1; round <= 5; round++) {
        env.server.guess('owner');
        await env.run(tester, sec(11));
      }
      await env.run(tester, sec(2));
      expect(key('podium-1'), findsOneWidget);
      sound(tester, 'finish');
    });
  }

  group('every real answer of the server is drawn', () {
    for (final MapEntry(key: name, :value) in roomFixtures.entries) {
      if (value is! Map<String, Object?>) continue;
      final phase = (value['room'] as Map<String, Object?>?)?['phase'];
      if (phase == null || phase == 'lobby') continue;
      for (final size in const [Size(1536, 730), Size(390, 844)]) {
        testWidgets('$name ${size.width}', (tester) async {
          final env = RoomEnv();
          env.server.joinAnswers.add(value.cast<String, dynamic>());
          env.client.swallow.add('get_room_state');
          await env.open(tester, size: size);
          await env.run(tester);
          final state = env.client.state;
          expect(state, isA<RoomActive>());
          expect((state as RoomActive).phase, isA<RoomGamePhase>());
          sound(tester, name);
        });
      }
    }
  });
}
