import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/game_models.dart';
import 'package:histoguessr/core/api/supabase_game_api.dart';
import 'package:histoguessr/core/map/geo_point.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

void main() {
  late List<(String, Map<String, dynamic>)> calls;
  late Object? response;
  late SupabaseGameApi api;

  setUp(() {
    calls = [];
    response = null;
    api = SupabaseGameApi((fn, params) async {
      calls.add((fn, params));
      if (response is Exception) throw response!;
      return response;
    });
  });

  test('count sends the p_* filter params only', () async {
    response = {'count': 6, 'enough': true};
    final r = await api.countFreeGameImages(
      const FreeGameFilters(eraIds: ['x'], regionId: 'turkey', kind: 'real'),
    );
    expect(r.enough, isTrue);
    expect(calls.single.$1, 'count_free_game_images');
    expect(calls.single.$2, {
      'p_era_ids': ['x'],
      'p_region_id': 'turkey',
      'p_kind': 'real',
    });
  });

  test('submit_guess sends only ids and the guess', () async {
    response = {'round_id': 'r'};
    await expectLater(
      api.submitGuess('r', year: 1900, point: const GeoPoint(1, 2)),
      throwsA(isA<ParseError>()),
    );
    expect(calls.single.$1, 'submit_guess');
    expect(calls.single.$2, {
      'p_round_id': 'r',
      'p_year': 1900,
      'p_lat': 1.0,
      'p_lng': 2.0,
    });
  });

  test('time-up notice sends null year and point', () async {
    response = <String, Object?>{};
    await expectLater(
      api.submitGuess('r', year: null, point: null),
      throwsA(isA<GameError>()),
    );
    expect(calls.single.$2['p_year'], isNull);
    expect(calls.single.$2['p_lat'], isNull);
  });

  test('rpc names and parameters of the other calls', () async {
    response = <String, Object?>{};
    final fs = <Future<Object?> Function()>[
      () => api.startRound('g'),
      () => api.revealHint('r'),
      () => api.startDailyGame(),
      () => api.getDailyStatus(),
      () => api.createFreeGame(
        const FreeGameFilters(),
        roundTimeLimitSeconds: 60,
      ),
    ];
    for (final f in fs) {
      try {
        await f();
      } on GameError {
        // An empty response is a parse error; only the call matters here.
      }
    }
    expect(calls.map((c) => c.$1), [
      'start_round',
      'reveal_hint',
      'start_daily_game',
      'get_daily_status',
      'create_free_game',
    ]);
    expect(calls[0].$2, {'p_game_id': 'g'});
    expect(calls[1].$2, {'p_round_id': 'r'});
    expect(calls[2].$2, isEmpty);
    expect(calls[4].$2['p_round_time_limit_seconds'], 60);
  });

  test('server errors become typed GameErrors', () async {
    response = const sb.PostgrestException(
      message: 'not_enough_images',
      code: '55000',
    );
    await expectLater(
      api.createFreeGame(const FreeGameFilters()),
      throwsA(isA<NotEnoughImages>()),
    );
  });

  group('getFilterOptions order', () {
    // A reader that answers newest-first, like postgrest-dart's default
    // (descending) order does.
    SupabaseGameApi withRows(Map<String, List<Map<String, dynamic>>> t) =>
        SupabaseGameApi((_, _) async => null, null, (table) async => t[table]!);

    test(
      'is ascending by sort_order whatever order the rows arrive in',
      () async {
        final r = await withRows({
          'eras': [
            {'id': 'modern', 'sort_order': 6},
            {'id': 'early_twentieth', 'sort_order': 5},
            {'id': 'medieval', 'sort_order': 2},
            {'id': 'ancient', 'sort_order': 1},
          ],
          'regions': [
            {'id': 'oceania', 'sort_order': 7},
            {'id': 'europe', 'sort_order': 2},
            {'id': 'turkey', 'sort_order': 1},
          ],
        }).getFilterOptions();
        expect(r.eraIds, ['ancient', 'medieval', 'early_twentieth', 'modern']);
        expect(r.regionIds, ['turkey', 'europe', 'oceania']);
      },
    );
  });
}
