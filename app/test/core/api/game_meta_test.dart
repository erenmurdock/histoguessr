import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/supabase_game_api.dart';

SupabaseGameApi _api(Future<Map<String, dynamic>?> Function(String) row) =>
    SupabaseGameApi((fn, params) async => null, row);

void main() {
  test('reads the columns of a free game', () async {
    final api = _api(
      (id) async => {
        'mode': 'free',
        'daily_date': null,
        'filter_region_id': 'turkey',
        'total_score': 27000,
      },
    );
    final meta = await api.getGameMeta('g1');
    expect(meta.totalScore, 27000);
    expect(meta.isDaily, isFalse);
    expect(meta.regionId, 'turkey');
    expect(meta.dailyDate, isNull);
  });

  test('daily game carries its date', () async {
    final api = _api(
      (id) async => {
        'mode': 'daily',
        'daily_date': '2026-11-17',
        'filter_region_id': null,
      },
    );
    final meta = await api.getGameMeta('g1');
    expect(meta.isDaily, isTrue);
    expect(meta.dailyDate, '2026-11-17');
  });

  test('no visible row (missing or someone else\'s) -> GameNotFound', () {
    final api = _api((id) async => null);
    expect(api.getGameMeta('g1'), throwsA(isA<GameNotFound>()));
  });

  test('malformed row -> ParseError', () {
    final api = _api((id) async => {'mode': 'weird'});
    expect(api.getGameMeta('g1'), throwsA(isA<ParseError>()));
  });

  test('network failure is mapped', () {
    final api = _api((id) async => throw Exception('SocketException: x'));
    expect(api.getGameMeta('g1'), throwsA(isA<GameError>()));
  });
}
