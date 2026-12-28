import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/json_reader.dart';
import 'package:histoguessr/core/api/models/room_models.dart';
import 'package:histoguessr/l10n/app_localizations_en.dart';
import 'package:histoguessr/l10n/app_localizations_tr.dart';
import 'package:histoguessr/l10n/game_error_l10n.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../helpers/room_fixtures.dart';

RoomSnapshot _snapshot(String name) =>
    RoomSnapshot.fromJson(roomFixtures[name]);
T _phase<T extends RoomPhase>(String name) => _snapshot(name).phase as T;

/// The keys the contract allows to be null.
const _nullable = {
  'owner_seat',
  'region_id',
  'settings.kind',
  'my_guess',
  'my_guess.year',
  'my_guess.lat',
  'my_guess.lng',
  'previous_rank',
  'answer',
  'story',
  'story_en',
  'story_source_url',
  'guess',
  'year_error',
  'distance_km',
  'time_ms',
  'era_ids',
  'location_label_tr',
  'location_label_en',
  'result_title_tr',
  'result_title_en',
  'source_url',
  'author',
  'license',
  'ai_model',
  'ai_generated_on',
};

void main() {
  final states = [
    for (final e in roomFixtures.entries)
      if (e.value case {'status': 'ok', 'room': _}) e.key,
  ];

  test('every real sample is read', () {
    expect(states.length, greaterThanOrEqualTo(20));
    for (final e in roomFixtures.entries) {
      if (e.key == 'errors' || e.key == 'accepted' || e.key == 'left') continue;
      final value = e.key.startsWith('join')
          ? JoinReply.fromJson(e.value)
          : e.key.startsWith('create')
          ? CreateReply.fromJson(e.value)
          : RoomReply.fromJson(e.value);
      expect(leaves(value).length, greaterThanOrEqualTo(0), reason: e.key);
      // Same answer = equal value; the controller compares states.
      if (value case final RoomSnapshot s when s.phase is LobbyPhase) {
        expect(RoomReply.fromJson(e.value), s);
        expect(RoomReply.fromJson(e.value).hashCode, s.hashCode);
      }
    }
  });

  test('a missing or wrong field is refused, wherever it is', () {
    var tried = 0;
    for (final name in states) {
      final original = jsonEncode(roomFixtures[name]);
      final paths = <List<Object>>[];
      void walk(Object? v, List<Object> path) {
        if (v is Map) {
          v.forEach((k, x) {
            paths.add([...path, k as String]);
            walk(x, [...path, k]);
          });
        } else if (v is List && v.isNotEmpty) {
          walk(v.first, [...path, 0]);
        }
      }

      walk(roomFixtures[name], []);
      for (final path in paths) {
        final key = path.last as String;
        final names = path.whereType<String>().toList();
        final two = names.length < 2 ? key : '${names[names.length - 2]}.$key';
        for (final broken in [
          _Remove(),
          <String, int>{'no': 1},
        ]) {
          final optional = _nullable.contains(key) || _nullable.contains(two);
          if (broken is _Remove && optional) continue;
          // An object without the three keys reads as the empty notice.
          if (key == 'my_guess') continue;
          final copy = jsonDecode(original);
          Object? at = copy;
          for (final step in path.take(path.length - 1)) {
            at = step is int ? (at! as List)[step] : (at! as Map)[step];
          }
          if (broken is _Remove) {
            (at! as Map).remove(key);
          } else {
            (at! as Map)[key] = broken;
          }
          tried++;
          expect(
            () => RoomReply.fromJson(copy),
            throwsA(isA<ApiParseException>()),
            reason: '$name: $path $broken',
          );
        }
      }
    }
    expect(tried, greaterThan(500));
  });

  test('unknown status and phase are refused', () {
    expect(
      () => RoomReply.fromJson({'status': 'new'}),
      throwsA(isA<ApiParseException>()),
    );
    expect(
      () => JoinReply.fromJson({'status': 'new'}),
      throwsA(isA<ApiParseException>()),
    );
    expect(
      () => JoinReply.fromJson({
        'status': 'in_other_room',
        'code': 'ABCDEF',
        'phase': 'new',
      }),
      throwsA(isA<ApiParseException>()),
    );
    // An action answers with the full state only.
    expect(
      () => RoomSnapshot.fromJson(roomFixtures['unchanged']),
      throwsA(isA<ApiParseException>()),
    );
  });

  test('join and create: every answer is a type of its own', () {
    JoinReply join(String name) => JoinReply.fromJson(roomFixtures[name]);
    expect(join('join_ok'), isA<JoinEntered>());
    expect(join('join_not_found'), isA<JoinNotFound>());
    expect(join('join_kicked'), isA<JoinKicked>());
    expect(join('join_in_progress'), isA<JoinInProgress>());
    expect(join('join_full'), isA<JoinFull>());
    final wait = join('join_too_many_attempts') as JoinTooManyAttempts;
    expect(wait.retryAfter.inMinutes, inInclusiveRange(9, 10));
    final other = join('join_in_other_room') as JoinInOtherRoom;
    expect(other.code, hasLength(6));
    expect(other.phase, RoomPhaseName.lobby);
    expect(CreateReply.fromJson(roomFixtures['create_ok']), isA<RoomCreated>());
    expect(
      CreateReply.fromJson(roomFixtures['create_in_other_room']),
      isA<CreateInOtherRoom>(),
    );
    expect(
      RoomReply.fromJson(roomFixtures['state_kicked']),
      const RoomKicked(),
    );
    expect(
      RoomReply.fromJson(roomFixtures['state_closed']),
      const RoomClosed(),
    );
  });

  test('unchanged carries version, time and connected seats', () {
    final r = RoomReply.fromJson(roomFixtures['unchanged']) as RoomUnchanged;
    expect(r.connected, [1, 2]);
    expect(r.serverNow.isUtc, isTrue);
  });

  test('lobby of 2 and 10', () {
    final two = _snapshot('lobby_2');
    expect(two.phase, const LobbyPhase());
    expect(two.ownerSeat, two.mySeat);
    expect([for (final p in two.players) p.ready], [false, true]);
    expect([for (final p in two.players) p.isGuest], [true, false]);
    expect(two.settings.filters.eraIds, ['a139_e']);
    expect(two.settings.roundTimeLimitSeconds, 60);
    final ten = _snapshot('lobby_10');
    expect(ten.players, hasLength(10));
    expect(ten.mySeat, 10);
  });

  test('countdown', () {
    final s = _snapshot('countdown_2');
    final p = s.phase as CountdownPhase;
    expect(p.startsAt.difference(s.serverNow).inMilliseconds, 3000);
    expect((p.gameNo, p.roundCount, p.players.length), (1, 5, 2));
  });

  test('open round: own guess none / sent / empty, earlier standings', () {
    final open = _phase<PlayingPhase>('playing_2_open');
    expect(open.mySubmission, isNull);
    expect(open.submittedSeats, isEmpty);
    expect(open.standings, isEmpty);
    expect(open.deadlineAt.difference(open.startedAt).inSeconds, 63);
    final sent = _phase<PlayingPhase>('playing_2_sent');
    expect(sent.mySubmission!.guess!.year, 1955);
    expect(sent.mySubmission!.guess!.point.lat, 41.5);
    final other = _phase<PlayingPhase>('playing_2_other_sent');
    expect(other.mySubmission, isNull);
    expect(other.submittedSeats, [1]);
    final blank = _phase<PlayingPhase>('playing_2_blank');
    expect(blank.mySubmission, isNotNull);
    expect(blank.mySubmission!.guess, isNull);
    final second = _phase<PlayingPhase>('playing_2_round2');
    expect(second.standings, hasLength(2));
    expect(_phase<PlayingPhase>('playing_10').submittedSeats, hasLength(6));
  });

  test('a half filled own guess is refused', () {
    final json = jsonDecode(
      jsonEncode(roomFixtures['playing_2_sent']),
    ) as Map<String, dynamic>;
    ((json['game'] as Map)['my_guess'] as Map)['lat'] = null;
    expect(() => RoomReply.fromJson(json), throwsA(isA<ApiParseException>()));
  });

  test('result: scores, closest, ranks, a missing answer', () {
    final r = _phase<ResultPhase>('result_2');
    expect(r.answer!.yearMin, 1951);
    expect(r.closestSeats, [1]);
    expect(r.results.first.roundScore, greaterThan(0));
    expect(r.results.first.timeMs, isNull);
    expect(r.standings.first.previousRank, isNull);
    expect(r.endsAt.difference(r.skipFrom).inSeconds, 5);
    final nobody = _phase<ResultPhase>('result_2_nobody');
    expect(nobody.closestSeats, isEmpty);
    expect([for (final x in nobody.results) x.guess], [null, null]);
    expect(nobody.standings.first.previousRank, isNotNull);
    expect(nobody.answer!.aiModel, isNotNull);
    final gone = _phase<ResultPhase>('result_2_no_answer');
    expect(gone.answer, isNull);
    expect(gone.results, hasLength(2));
  });

  test('finished: rounds, stories, times, a player who left', () {
    final f = _phase<FinishedPhase>('finished_2');
    expect(f.rounds, hasLength(5));
    expect(f.rounds[0].story!.en, isNotNull);
    expect(f.rounds[1].story, isNull);
    expect(f.rounds[2].story!.en, isNull);
    expect(f.rounds.first.results.first.timeMs, isNotNull);
    expect(f.standings.first.timeMs, greaterThan(0));
    final ten = _phase<FinishedPhase>('finished_10');
    expect([for (final p in ten.players) p.left].where((x) => x), hasLength(1));
    expect(ten.standings, hasLength(10));
    expect(_snapshot('finished_10').players, hasLength(9));
  });

  test('every error the server really raised has a type and both texts', () {
    final errors = (roomFixtures['errors']! as List)
        .cast<Map<String, dynamic>>();
    expect(errors.length, greaterThanOrEqualTo(25));
    for (final e in errors) {
      final error = GameError.fromException(
        sb.PostgrestException(
          message: e['message'] as String,
          code: e['code'] as String,
        ),
      );
      expect(error, isNot(isA<UnknownGameError>()), reason: '$e');
      expect((error.code, error.sqlState), (e['message'], e['code']));
      expect(AppLocalizationsTr().messageFor(error), isNotEmpty);
      expect(AppLocalizationsEn().messageFor(error), isNotEmpty);
    }
  });
}

class _Remove {
  @override
  String toString() => 'removed';
}
