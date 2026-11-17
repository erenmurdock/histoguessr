import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/json_reader.dart';
import 'package:histoguessr/core/api/models/summary_models.dart';
import 'package:histoguessr/core/api/supabase_game_api.dart';

Map<String, dynamic> _round(
  int n, {
  Map<String, dynamic>? guess,
  bool timedOut = false,
}) => {
  'round_number': n,
  'image': {
    'storage_key': '0123456789abcdef0123456789abcdef.webp',
    'kind': n.isEven ? 'ai' : 'real',
    'width': 1600,
    'height': 1067,
  },
  'answer': {
    'year_min': 1873,
    'year_max': 1877,
    'lat': 41.0,
    'lng': 29,
    'location_label_tr': 'İstanbul',
    'location_label_en': 'Istanbul',
    'result_title_tr': 'Galata',
    'result_title_en': 'Galata Bridge',
  },
  'guess': timedOut ? null : (guess ?? {'year': 1880, 'lat': 39.5, 'lng': 35}),
  'timed_out': timedOut,
  'score': {
    'year_score': timedOut ? 0 : 4000,
    'location_score': timedOut ? 0 : 3000,
    'hint_penalty': 500,
    'round_score': timedOut ? 0 : 6500,
    'year_error': timedOut ? null : 3,
    'distance_km': timedOut ? null : 321.5,
  },
};

Map<String, dynamic> _summary({String mode = 'free', String? date}) => {
  'game': {
    'game_id': 'g1',
    'mode': mode,
    'daily_date': date,
    'filter_region_id': null,
    'filter_kind': null,
    'total_score': 13000,
    'round_count': 5,
    'finished_at': '2026-11-17T12:00:00+00:00',
  },
  'rounds': [_round(1), _round(2, timedOut: true)],
};

void main() {
  test('parses a finished game with a timed-out round', () {
    final g = FinishedGame.fromJson(_summary());
    expect(g.isDaily, isFalse);
    expect(g.totalScore, 13000);
    expect(g.finishedAt, DateTime.utc(2026, 11, 17, 12));
    expect(g.rounds, hasLength(2));
    final r1 = g.rounds[0];
    expect(r1.isAi, isFalse);
    expect(r1.guess!.year, 1880);
    expect(r1.yearError, 3);
    expect(r1.distanceKm, 321.5);
    expect(r1.hintPenalty, 500);
    final r2 = g.rounds[1];
    expect(r2.isAi, isTrue);
    expect(r2.timedOut, isTrue);
    expect(r2.guess, isNull);
    expect(r2.yearError, isNull);
    expect(r2.distanceKm, isNull);
  });

  test('daily game keeps its date', () {
    final g = FinishedGame.fromJson(
      _summary(mode: 'daily', date: '2026-11-17'),
    );
    expect(g.isDaily, isTrue);
    expect(g.dailyDate, '2026-11-17');
  });

  test('titleFor falls back to the other language', () {
    final r = FinishedGame.fromJson(_summary()).rounds.first;
    expect(r.titleFor('tr'), 'Galata');
    expect(r.titleFor('en'), 'Galata Bridge');
    final map = _round(1);
    (map['answer'] as Map)['result_title_en'] = '  ';
    final only = FinishedRound.fromJson(JsonReader(map));
    expect(only.titleFor('en'), 'Galata');
  });

  test('a bad mode or a missing field is a parse error', () {
    expect(
      () => FinishedGame.fromJson(_summary(mode: 'weird')),
      throwsA(isA<ApiParseException>()),
    );
    final broken = _summary();
    ((broken['rounds'] as List).first as Map).remove('score');
    expect(
      () => FinishedGame.fromJson(broken),
      throwsA(isA<ApiParseException>()),
    );
  });

  test('getGameSummary calls get_game_summary with the game id only', () async {
    final calls = <(String, Map<String, dynamic>)>[];
    final api = SupabaseGameApi((fn, params) async {
      calls.add((fn, params));
      return _summary();
    });
    final g = await api.getGameSummary('game-1');
    expect(g.gameId, 'g1');
    expect(calls.single.$1, 'get_game_summary');
    expect(calls.single.$2, {'p_game_id': 'game-1'});
  });

  test('a contract violation becomes ParseError', () async {
    final api = SupabaseGameApi((fn, params) async => {'game': 1});
    await expectLater(api.getGameSummary('g'), throwsA(isA<ParseError>()));
  });
}
