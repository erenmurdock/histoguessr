import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/game_models.dart';
import 'package:histoguessr/core/api/models/guess_models.dart';
import 'package:histoguessr/core/api/models/room_models.dart';
import 'package:histoguessr/core/api/supabase_room_api.dart';
import 'package:histoguessr/core/map/geo_point.dart';

import '../../helpers/room_fixtures.dart';

void main() {
  late String called;
  late Map<String, dynamic> sent;
  SupabaseRoomApi api(String answer) => SupabaseRoomApi((fn, params) async {
    called = fn;
    sent = params;
    return roomFixtures[answer];
  });

  test('each call uses the function and exactly its parameters', () async {
    // Parameter names straight from the migrations.
    final sql =
        [
              '20261229100100_a13_1_room_rpcs',
              '20261229110100_a13_2_room_game_rpcs',
            ]
            .map(
              (f) => File('../supabase/migrations/$f.sql').readAsStringSync(),
            )
            .join();
    final declared = <String, Set<String>>{
      for (final m in RegExp(
        r'create function public\.(\w+)\(([^)]*)\)',
      ).allMatches(sql))
        m[1]!: {for (final p in RegExp(r'\bp_\w+').allMatches(m[2]!)) p[0]!},
    };
    expect(declared, hasLength(12));
    const guess = GuessEcho(year: -499, point: GeoPoint(37.5, 27.25));
    const settings = RoomSettings(
      filters: FreeGameFilters(eraIds: ['ancient'], regionId: 'turkey'),
      roundTimeLimitSeconds: 30,
    );
    final calls = <(Future<Object?> Function(), String, Map<String, dynamic>)>[
      (
        () => api('create_ok').createRoom(leaveCurrent: true),
        'create_room',
        {
          'p_era_ids': null,
          'p_region_id': null,
          'p_kind': null,
          'p_round_time_limit_seconds': 60,
          'p_leave_current': true,
        },
      ),
      (
        () => api('join_ok').joinRoom('abc 234'),
        'join_room',
        {'p_code': 'abc 234', 'p_leave_current': false},
      ),
      (
        () => api('unchanged').getRoomState('r', knownVersion: 4),
        'get_room_state',
        {'p_room_id': 'r', 'p_known_version': 4},
      ),
      (
        () => api('lobby_2').updateSettings('r', settings),
        'update_room_settings',
        {
          'p_room_id': 'r',
          'p_era_ids': ['ancient'],
          'p_region_id': 'turkey',
          'p_kind': null,
          'p_round_time_limit_seconds': 30,
        },
      ),
      (
        () => api('lobby_2').setIdentity('r', displayName: 'Ada'),
        'set_room_identity',
        {'p_room_id': 'r', 'p_display_name': 'Ada', 'p_avatar_id': null},
      ),
      (
        () => api('lobby_2').setReady('r', ready: true),
        'set_room_ready',
        {'p_room_id': 'r', 'p_ready': true},
      ),
      (
        () => api('kick_ok').kickPlayer('r', seat: 2, joinNo: 3),
        'kick_room_player',
        {'p_room_id': 'r', 'p_seat': 2, 'p_join_no': 3},
      ),
      (
        () => api('left').leaveRoom('r').then((_) => null),
        'leave_room',
        {'p_room_id': 'r'},
      ),
      (
        () => api('countdown_2').startRoom('r'),
        'start_room',
        {'p_room_id': 'r'},
      ),
      (
        () => api('accepted').submitGuess('r', 2, guess).then((_) => null),
        'submit_room_guess',
        {
          'p_room_id': 'r',
          'p_round': 2,
          'p_year': -499,
          'p_lat': 37.5,
          'p_lng': 27.25,
        },
      ),
      (
        () => api('accepted').submitGuess('r', 2, null).then((_) => null),
        'submit_room_guess',
        {
          'p_room_id': 'r',
          'p_round': 2,
          'p_year': null,
          'p_lat': null,
          'p_lng': null,
        },
      ),
      (
        () => api('result_2').skipResult('r', 1),
        'skip_room_result',
        {'p_room_id': 'r', 'p_round': 1},
      ),
      (
        () => api('reopen_ok').reopenRoom('r'),
        'reopen_room',
        {'p_room_id': 'r'},
      ),
    ];
    for (final (call, function, params) in calls) {
      await call();
      expect(called, function);
      expect(sent, params);
      expect(sent.keys.toSet(), declared[function], reason: function);
    }
    expect({for (final c in calls) c.$2}, declared.keys.toSet());
  });

  test('a wrong answer is a parse error, a lost one a network error', () async {
    await expectLater(
      api('left').submitGuess('r', 1, null),
      throwsA(isA<ParseError>()),
    );
    await expectLater(
      api('accepted').leaveRoom('r'),
      throwsA(isA<ParseError>()),
    );
    await expectLater(
      SupabaseRoomApi((_, _) => throw TimeoutException('')).startRoom('r'),
      throwsA(isA<NetworkError>()),
    );
  });
}
