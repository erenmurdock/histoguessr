import 'package:flutter_test/flutter_test.dart';

import 'fake_room_server.dart';
import 'room_fixtures.dart';

/// Key sets of every object and types of every value, by path.
void _collect(
  Object? value,
  String path,
  Map<String, Set<String>> keys,
  Map<String, Set<String>> types,
) {
  final type = switch (value) {
    null => 'null',
    num() => 'number',
    Map() => 'object',
    List() => 'list',
    _ => value.runtimeType.toString(),
  };
  (types[path] ??= {}).add(type);
  if (value is Map) {
    (keys[path] ??= {}).add(
      (value.keys.cast<String>().toList()..sort()).join(','),
    );
    value.forEach((k, v) => _collect(v, '$path.$k', keys, types));
  } else if (value is List) {
    for (final v in value) {
      _collect(v, '$path[]', keys, types);
    }
  }
}

String _kind(Object? answer) {
  final m = answer! as Map;
  if (m.containsKey('accepted')) return 'accepted';
  if (m['status'] != 'ok') return m['status'] as String;
  if (m['unchanged'] == true) return 'unchanged';
  return (m['room'] as Map)['phase'] as String;
}

void main() {
  test('the fake server answers in the shape of the real one', () async {
    final keys = <String, Map<String, Set<String>>>{};
    final types = <String, Map<String, Set<String>>>{};
    for (final e in roomFixtures.entries) {
      if (e.key == 'errors') continue;
      final kind = _kind(e.value);
      _collect(e.value, '', keys[kind] ??= {}, types[kind] ??= {});
    }

    final world = RoomWorld();
    final server = world.server..enter('friend');
    final seen = <String>{};
    void check(Object? answer) {
      final kind = _kind(answer);
      seen.add(kind);
      final k = <String, Set<String>>{}, t = <String, Set<String>>{};
      _collect(answer, '', k, t);
      k.forEach((path, sets) {
        expect(keys[kind]![path], containsAll(sets), reason: '$kind $path');
      });
      t.forEach((path, sets) {
        expect(types[kind]![path], containsAll(sets), reason: '$kind $path');
      });
    }

    Object? ask(String user, String f, [Map<String, dynamic> more = const {}]) {
      final answer = server.call(user, f, {
        'p_room_id': server.roomId,
        'p_code': server.code,
        ...more,
      });
      check(answer);
      return answer;
    }

    const settings = {
      'p_era_ids': null,
      'p_region_id': null,
      'p_kind': null,
      'p_round_time_limit_seconds': 60,
    };
    ask('owner', 'create_room', {...settings, 'p_leave_current': false});
    ask('owner', 'create_room', {...settings, 'p_leave_current': true});
    server.enter('friend');
    ask('owner', 'set_room_identity', {'p_avatar_id': 3});

    Object? state() => ask('owner', 'get_room_state');
    state();
    ask('owner', 'get_room_state', {'p_known_version': server.version});
    ask('owner', 'start_room');
    ask('late', 'join_room');
    await world.run(sec(3));
    for (var round = 1; round <= 5; round++) {
      state();
      ask('owner', 'submit_room_guess', {
        'p_round': round,
        'p_year': 1950,
        'p_lat': 1.5,
        'p_lng': 2.5,
      });
      state();
      if (round == 2) {
        await world.run(sec(65));
      } else {
        server.guess('friend');
      }
      state();
      await world.run(sec(10));
    }
    state();
    ask('owner', 'reopen_room');
    server.leave('friend', 'kicked');
    ask('friend', 'get_room_state');
    ask('friend', 'join_room');
    server.close();
    state();
    ask('late', 'join_room');
    expect(
      seen,
      containsAll([
        'lobby',
        'countdown',
        'playing',
        'result',
        'finished',
        'unchanged',
        'accepted',
        'in_progress',
        'not_found',
        'in_other_room',
        'kicked',
        'closed',
      ]),
    );
  });
}
