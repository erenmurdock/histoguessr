import 'dart:convert';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/features/room/game/room_game_metrics.dart';
import 'package:histoguessr/features/room/game/room_ranking.dart';
import 'package:histoguessr/features/room/game/room_share.dart';
import 'package:histoguessr/features/room/game/room_titles.dart';
import 'package:histoguessr/features/room/room_state.dart';

import '../../helpers/room_fixtures.dart';

/// One result: points for year and place, km (null = no guess) and time.
typedef _R = (int year, int place, double? km, int ms);

/// A finished game of five rounds with the given results by seat.
FinishedPhase _finished(
  Map<int, List<_R>> results, {
  Set<int> left = const {},
}) {
  final json = jsonDecode(jsonEncode(roomFixtures['finished_2'])) as Map;
  final game = json['game'] as Map;
  final seats = results.keys.toList();
  game['players'] = [
    for (final s in seats)
      {
        'seat': s,
        'display_name': 'P$s',
        'avatar_id': s,
        'is_guest': false,
        'left': left.contains(s),
      },
  ];
  final rounds = game['rounds'] as List;
  for (var i = 0; i < 5; i++) {
    (rounds[i] as Map)
      ..['closest_seats'] = <int>[]
      ..['results'] = [
        for (final s in seats)
          if (results[s]![i] case final r)
            {
              'seat': s,
              'guess': r.$3 == null
                  ? null
                  : {'lat': 1.0, 'lng': 1.0, 'year': 1900},
              'timed_out': r.$3 == null,
              'year_score': r.$1,
              'location_score': r.$2,
              'round_score': r.$1 + r.$2,
              'year_error': r.$3 == null ? null : 1,
              'distance_km': r.$3,
              'time_ms': r.$4,
            },
      ];
  }
  int total(int s) => results[s]!.fold(0, (a, r) => a + r.$1 + r.$2);
  int time(int s) => results[s]!.fold(0, (a, r) => a + r.$4);
  bool ahead(int a, int b) =>
      total(a) > total(b) || total(a) == total(b) && time(a) < time(b);
  final rows = [
    for (final s in seats)
      {
        'seat': s,
        'total_score': total(s),
        'time_ms': time(s),
        'rank': 1 + seats.where((o) => ahead(o, s)).length,
      },
  ]..sort((a, b) => a['rank']!.compareTo(b['rank']!));
  game['standings'] = rows;
  return (RoomReply.fromJson(json.cast()) as RoomSnapshot).phase
      as FinishedPhase;
}

List<_R> _all(_R r) => List.filled(5, r);

RoomActive _room(RoomPhase phase, {Set<int> offline = const {}}) => RoomActive(
  roomId: 'r',
  code: 'ABC234',
  kind: 'party',
  maxPlayers: 10,
  settings:
      (RoomReply.fromJson(roomFixtures['lobby_2']!) as RoomSnapshot).settings,
  mySeat: 1,
  ownerSeat: 1,
  players: [
    if (phase is RoomGamePhase)
      for (final p in phase.players)
        if (!p.left)
          RoomPlayer(
            seat: p.seat,
            joinNo: p.seat,
            name: p.displayName,
            avatarId: p.avatarId,
            isGuest: p.isGuest,
            ready: true,
            connected: !offline.contains(p.seat),
            isMe: p.seat == 1,
            isOwner: p.seat == 1,
          ),
  ],
  phase: phase,
  secondsLeft: 5,
  canSkip: false,
  draft: null,
  link: RoomLink.values.first,
  busy: null,
  actionError: null,
);

void main() {
  group('titles', () {
    test('each goes to who really was the best', () {
      final t = awardTitles(
        _finished({
          1: _all((4000, 1000, 900, 50000)),
          2: _all((1000, 3900, 800, 50000)),
          3: [
            (100, 100, 3, 50000),
            ...List.filled(4, (100, 100, 700.0, 50000)),
          ],
          4: _all((50, 50, 600, 9000)),
        }),
      );
      expect(t, {
        1: RoomTitle.timeTraveler,
        2: RoomTitle.compass,
        3: RoomTitle.sharpshooter,
        4: RoomTitle.lightning,
      });
    });

    test('one title each; the second best never gets a false one', () {
      // Seat 1 is the best at everything.
      final t = awardTitles(
        _finished({
          1: _all((4000, 4000, 10, 1000)),
          2: [
            (2000, 2000, 500, 60000),
            ...List.filled(4, (1000, 1000, 500.0, 60000)),
          ],
        }),
      );
      expect(t, {1: RoomTitle.timeTraveler});
    });

    test('equal bests: the higher ranked one without a title', () {
      final t = awardTitles(
        _finished({
          1: _all((3000, 3000, 300, 5000)),
          2: _all((3000, 3000, 300, 6000)),
        }),
      );
      expect(t[1], RoomTitle.timeTraveler);
      expect(t[2], RoomTitle.compass);
    });

    test('no speed and steadiness for who missed a round', () {
      final t = awardTitles(
        _finished({
          1: _all((4000, 4000, 10, 50000)),
          2: [
            (0, 0, null, 60000),
            ...List.filled(4, (1000, 1000, 500.0, 1000)),
          ],
        }),
      );
      expect(t.containsKey(2), isFalse);
    });

    test('a comeback needs two places', () {
      List<_R> late(int first, int then) => [
        (first, 0, 500, 50000),
        ...List.filled(4, (then, 0, 500.0, 50000)),
      ];
      final t = awardTitles(
        _finished({
          1: [(3000, 0, 5, 50000), ...List.filled(4, (100, 900, 5.0, 50000))],
          2: [(2000, 0, 90, 4000), ...List.filled(4, (100, 0, 90.0, 4000))],
          3: [(0, 0, null, 60000), ...late(0, 0).skip(1)],
          4: late(100, 1200),
        }),
      );
      // Seat 4 was third and won: the year title comes first.
      expect(t[4], RoomTitle.timeTraveler);
      expect(t.values.toSet().length, t.length);
      expect(t.values, isNot(contains(RoomTitle.comeback)));
    });

    test('nothing for who left, for one person or for no points', () {
      expect(
        awardTitles(
          _finished(
            {
              1: _all((4000, 4000, 10, 1000)),
              2: _all((10, 10, 500, 9000)),
              3: _all((5, 5, 600, 9500)),
            },
            left: {1},
          ),
        ).keys,
        isNot(contains(1)),
      );
      expect(awardTitles(_finished({1: _all((1, 1, 1, 1))})), isEmpty);
      expect(
        awardTitles(
          _finished({
            1: _all((0, 0, null, 60000)),
            2: _all((0, 0, null, 60000)),
          }),
        ),
        isEmpty,
      );
    });
  });

  group('ranking', () {
    test('who is here, who left and who lost the connection', () {
      final f = _finished(
        {1: _all((5, 5, 1, 1)), 2: _all((4, 4, 1, 1)), 3: _all((3, 3, 1, 1))},
        left: {3},
      );
      final r = finalRanking(_room(f, offline: {2}), f);
      expect([for (final x in r) x.face.seat], [1, 2, 3]);
      expect([for (final x in r) x.face.here], [true, false, false]);
      expect([for (final x in r) x.face.left], [false, false, true]);
      expect(r.first.face.isMe, isTrue);
    });

    test('the podium stands second, first, third, also with fewer', () {
      List<int> order(int n) {
        final f = _finished({
          for (var i = 1; i <= n; i++) i: _all((900 - i, 0, 1, 1)),
        });
        return [for (final p in podiumOrder(finalRanking(_room(f), f))) p.rank];
      }

      expect(order(1), [1]);
      expect(order(2), [2, 1]);
      expect(order(3), [2, 1, 3]);
      expect(order(8), [2, 1, 3]);
    });

    test('what stands beside the podium', () {
      expect(
        [for (var n = 1; n <= 10; n++) besidePodium(n)],
        [
          for (var i = 0; i < 3; i++) BesidePodium.rounds,
          for (var i = 0; i < 3; i++) BesidePodium.everybody,
          for (var i = 0; i < 4; i++) BesidePodium.rest,
        ],
      );
    });

    test('winners of a round: one, equal ones, nobody', () {
      final f = _finished({
        1: [
          (9, 0, 1, 1),
          (5, 0, 1, 1),
          (0, 0, null, 9),
          ...List.filled(2, (1, 0, 1.0, 1)),
        ],
        2: [
          (3, 0, 1, 1),
          (5, 0, 1, 1),
          (0, 0, null, 9),
          ...List.filled(2, (1, 0, 1.0, 1)),
        ],
      });
      expect(
        [for (final r in f.rounds.take(3)) roundWinners(r)],
        [
          [1],
          [1, 2],
          isEmpty,
        ],
      );
    });

    test('after a round: places won, no guess, first round has no move', () {
      for (final name in ['result_2', 'result_10', 'result_2_nobody']) {
        final p =
            (RoomReply.fromJson(roomFixtures[name]!) as RoomSnapshot).phase
                as ResultPhase;
        final rows = rankAfterRound(_room(p), p);
        expect(rows.length, p.standings.length, reason: name);
        for (final (i, r) in rows.indexed) {
          final s = p.standings[i];
          expect(r.total, s.totalScore);
          expect(
            r.moved,
            s.previousRank == null ? isNull : s.previousRank! - s.rank,
          );
          final x = p.results.where((x) => x.seat == s.seat).firstOrNull;
          expect(r.guessed, x?.guess != null);
          expect(r.gained, x?.roundScore ?? 0);
        }
      }
    });
  });

  test('shared text: names and totals only', () {
    expect(
      buildRoomShareText(
        heading: 'PastPin · Arkadaşlarla',
        ranking: [
          (rank: 1, name: 'Zeynep', total: '41.203'),
          (rank: 1, name: 'Eren', total: '41.203'),
        ],
        site: 'pastpin.app',
      ),
      'PastPin · Arkadaşlarla\n1. Zeynep 41.203\n1. Eren 41.203\npastpin.app',
    );
  });

  test('the map has room and stays inside the window at every size', () {
    for (final size in const [
      Size(1920, 910),
      Size(1536, 730),
      Size(1440, 800),
      Size(1366, 650),
      Size(900, 500),
      Size(360, 740),
      Size(390, 844),
      Size(844, 390),
      Size(768, 1024),
    ]) {
      for (final view in RoomStageView.values) {
        for (var n = 1; n <= 10; n++) {
          for (final skip in [false, true]) {
            final s = RoomStage.of(
              window: size,
              insets: EdgeInsets.zero,
              view: view,
              waiting: n - 1,
              rows: n,
              skip: skip,
            );
            final reason = '$size $view $n skip=$skip';
            for (final r in [s.map, s.mapOpen]) {
              expect(r.left, greaterThanOrEqualTo(0), reason: reason);
              expect(r.top, greaterThanOrEqualTo(0), reason: reason);
              expect(r.right, lessThanOrEqualTo(size.width), reason: reason);
              expect(r.bottom, lessThanOrEqualTo(size.height), reason: reason);
            }
            expect(s.map.height, greaterThanOrEqualTo(80), reason: reason);
            expect(s.map.width, greaterThanOrEqualTo(200), reason: reason);
          }
        }
      }
    }
  });
}
