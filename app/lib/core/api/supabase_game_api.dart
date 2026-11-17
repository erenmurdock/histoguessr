import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../map/geo_point.dart';
import 'game_api.dart';
import 'game_error.dart';
import 'models/game_models.dart';
import 'models/guess_models.dart';
import 'models/round_models.dart';
import 'models/summary_models.dart';

/// Calls one RPC by name. The single entry point to the server.
typedef RpcInvoker = Future<dynamic> Function(
  String function,
  Map<String, dynamic> params,
);

/// Reads the own `games` row (four columns); null when no row is visible.
typedef GameRowReader = Future<Map<String, dynamic>?> Function(String gameId);

/// [GameApi] over Supabase RPC (8 RPCs). The only table read is [getGameMeta] (own
/// `games` row, four columns, through the `games_select_own` policy).
class SupabaseGameApi implements GameApi {
  SupabaseGameApi(this._rpc, [this._gameRow]);

  factory SupabaseGameApi.fromClient(sb.SupabaseClient client) =>
      SupabaseGameApi(
        (fn, params) => client.rpc(fn, params: params),
        (gameId) => client
            .from('games')
            .select('mode,daily_date,filter_region_id,total_score')
            .eq('id', gameId)
            .maybeSingle(),
      );

  final RpcInvoker _rpc;
  final GameRowReader? _gameRow;

  Future<T> _call<T>(
    String fn,
    Map<String, dynamic> params,
    T Function(Object? json) parse,
  ) async {
    try {
      return parse(await _rpc(fn, params));
    } on Object catch (e) {
      throw GameError.fromException(e);
    }
  }

  Map<String, dynamic> _filterParams(FreeGameFilters f) => {
    'p_era_ids': f.eraIds,
    'p_region_id': f.regionId,
    'p_kind': f.kind,
  };

  @override
  Future<FreeGameCount> countFreeGameImages(FreeGameFilters filters) => _call(
    'count_free_game_images',
    _filterParams(filters),
    FreeGameCount.fromJson,
  );

  @override
  Future<FreeGameCreated> createFreeGame(
    FreeGameFilters filters, {
    int? roundTimeLimitSeconds,
  }) => _call('create_free_game', {
    ..._filterParams(filters),
    'p_round_time_limit_seconds': roundTimeLimitSeconds,
  }, FreeGameCreated.fromJson);

  @override
  Future<RoundStart> startRound(String gameId) =>
      _call('start_round', {'p_game_id': gameId}, RoundStart.fromJson);

  @override
  Future<HintReveal> revealHint(String roundId) =>
      _call('reveal_hint', {'p_round_id': roundId}, HintReveal.fromJson);

  @override
  Future<GuessResult> submitGuess(
    String roundId, {
    required int? year,
    required GeoPoint? point,
  }) => _call('submit_guess', {
    'p_round_id': roundId,
    'p_year': year,
    'p_lat': point?.lat,
    'p_lng': point?.lng,
  }, GuessResult.fromJson);

  @override
  Future<DailyGame> startDailyGame() =>
      _call('start_daily_game', const {}, DailyGame.fromJson);

  @override
  Future<DailyStatus> getDailyStatus() =>
      _call('get_daily_status', const {}, DailyStatus.fromJson);

  @override
  Future<FinishedGame> getGameSummary(String gameId) =>
      _call('get_game_summary', {'p_game_id': gameId}, FinishedGame.fromJson);

  @override
  Future<GameMeta> getGameMeta(String gameId) async {
    final read = _gameRow;
    if (read == null) throw const UnknownGameError('no_game_reader');
    try {
      final row = await read(gameId);
      if (row == null) throw const GameNotFound();
      return GameMeta.fromJson(row);
    } on GameError {
      rethrow;
    } on Object catch (e) {
      throw GameError.fromException(e);
    }
  }
}
