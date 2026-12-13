import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../map/geo_point.dart';
import 'game_api.dart';
import 'game_error.dart';
import 'models/admin_models.dart';
import 'models/game_models.dart';
import 'models/guess_models.dart';
import 'models/identity_models.dart';
import 'models/merge_models.dart';
import 'models/profile_models.dart';
import 'models/resume_models.dart';
import 'models/round_models.dart';
import 'models/summary_models.dart';

/// Calls one RPC by name. The single entry point to the server.
typedef RpcInvoker = Future<dynamic> Function(
  String function,
  Map<String, dynamic> params,
);

/// Reads the own `games` row (four columns); null when no row is visible.
typedef GameRowReader = Future<Map<String, dynamic>?> Function(String gameId);

/// Updates columns of the caller's own `profiles` row (A7.3,
/// `profiles_update_own`; since A11.0a only `locale` is client-writable);
/// returns the number of rows changed.
typedef ProfileWriter = Future<int> Function(Map<String, dynamic> values);

/// Reads the caller's own `profiles` row (name, avatar, setup marker);
/// null when no row is visible (A11.0a, `profiles_select_own`).
typedef ProfileReader = Future<Map<String, dynamic>?> Function();

/// Counts the player's own `games` rows (`games_select_own`).
typedef OwnGameCounter = Future<int> Function();

/// Reads the active ids of a lookup table (`eras` or `regions`) ordered by
/// `sort_order`.
typedef LookupReader = Future<List<Map<String, dynamic>>> Function(
  String table,
);

/// [GameApi] over Supabase RPC (23 of the 25 RPCs; the two upload RPCs belong
/// to the upload Edge Function). Table reads: [getGameMeta] (own
/// `games` row, four columns, `games_select_own`), [getFilterOptions]
/// (`eras` / `regions` ids, `*_select_all`) and [getMyProfile] (own
/// `profiles` row, three columns, `profiles_select_own`).
class SupabaseGameApi implements GameApi {
  SupabaseGameApi(
    this._rpc, [
    this._gameRow,
    this._lookup,
    this._ownCount,
    this._profileWrite,
    this._profileRead,
  ]);

  factory SupabaseGameApi.fromClient(sb.SupabaseClient client) =>
      SupabaseGameApi(
        (fn, params) => client.rpc(fn, params: params),
        (gameId) => client
            .from('games')
            .select('mode,daily_date,filter_region_id,total_score')
            .eq('id', gameId)
            .maybeSingle(),
        (table) async => List<Map<String, dynamic>>.from(
          await client
              .from(table)
              .select('id,sort_order')
              .eq('is_active', true)
              // postgrest-dart orders DESCENDING unless told otherwise.
              .order('sort_order', ascending: true),
        ),
        () async => (await client.from('games').select('id').limit(1)).length,
        (values) async {
          final uid = client.auth.currentUser?.id;
          if (uid == null) throw const NotAuthenticated();
          final rows = await client
              .from('profiles')
              .update(values)
              .eq('user_id', uid)
              .select('user_id');
          return rows.length;
        },
        () async {
          final uid = client.auth.currentUser?.id;
          if (uid == null) throw const NotAuthenticated();
          return client
              .from('profiles')
              .select('display_name,avatar_id,nickname_set_at')
              .eq('user_id', uid)
              .maybeSingle();
        },
      );

  final RpcInvoker _rpc;
  final GameRowReader? _gameRow;
  final LookupReader? _lookup;
  final OwnGameCounter? _ownCount;
  final ProfileWriter? _profileWrite;
  final ProfileReader? _profileRead;

  @override
  Future<FilterOptions> getFilterOptions() async {
    final read = _lookup;
    if (read == null) throw const UnknownGameError('no_lookup_reader');
    try {
      final eras = await read('eras');
      final regions = await read('regions');
      // Sorted here too: the display order must not depend on the query.
      List<String> ids(List<Map<String, dynamic>> rows) => [
        for (final r
            in [...rows]..sort(
              (a, b) =>
                  (a['sort_order'] as num).compareTo(b['sort_order'] as num),
            ))
          r['id'] as String,
      ];
      return FilterOptions(eraIds: ids(eras), regionIds: ids(regions));
    } on Object catch (e) {
      throw GameError.fromException(e);
    }
  }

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
  Future<GameResume> resumeGame(String gameId) =>
      _call('resume_game', {'p_game_id': gameId}, GameResume.fromJson);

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

  @override
  Future<String> createMergeTicket() => _call('create_merge_ticket', const {}, (
    json,
  ) {
    if (json is String && RegExp(r'^[0-9a-f]{64}$').hasMatch(json)) return json;
    throw const ParseError('create_merge_ticket');
  });

  @override
  Future<MergeResult> claimMergeTicket(String token) =>
      _call('claim_merge_ticket', {'p_token': token}, MergeResult.fromJson);

  /// 0 or 1 (a head start is enough: only "played anything?" matters).
  @override
  Future<int> countOwnGames() async {
    final count = _ownCount;
    if (count == null) throw const UnknownGameError('no_game_counter');
    try {
      return await count();
    } on Object catch (e) {
      throw GameError.fromException(e);
    }
  }

  @override
  Future<AdminStatus> getAdminStatus() =>
      _call('get_admin_status', const {}, AdminStatus.fromJson);

  @override
  Future<AdminImagePage> adminListImages({
    int limit = 50,
    int offset = 0,
    String? status,
    String? kind,
    String? query,
  }) => _call('admin_list_images', {
    'p_limit': limit,
    'p_offset': offset,
    // Only the filters that are set: no filter = the server default (null).
    'p_status': ?status,
    'p_kind': ?kind,
    'p_query': ?query,
  }, AdminImagePage.fromJson);

  @override
  Future<AdminPoolStats> adminPoolStats() =>
      _call('admin_pool_stats', const {}, AdminPoolStats.fromJson);

  /// A8.3 writes: a table rule (23514, e.g. a daily set built at the same
  /// moment) is an admin error here, not the profile name rule.
  Future<AdminImageDetail> _adminImage(
    String fn,
    Map<String, dynamic> params,
  ) async {
    try {
      return await _call(fn, params, AdminImageDetail.fromJson);
    } on InvalidDisplayName {
      throw AdminImageError.constraintViolation;
    }
  }

  @override
  Future<AdminImageDetail> adminGetImage(String imageId) =>
      _adminImage('admin_get_image', {'p_image_id': imageId});

  @override
  Future<AdminImageDetail> adminCreateImage({
    required String uploadId,
    required AdminImageFields fields,
  }) => _adminImage('admin_create_image', {
    'p_upload_id': uploadId,
    'p_fields': fields.toJson(),
  });

  @override
  Future<AdminImageDetail> adminUpdateImage(
    String imageId, {
    required int revision,
    AdminImageFields? fields,
    String? uploadId,
  }) => _adminImage('admin_update_image', {
    'p_image_id': imageId,
    'p_expected_revision': revision,
    'p_fields': (fields ?? AdminImageFields()).toJson(),
    'p_upload_id': ?uploadId,
  });

  @override
  Future<AdminImageDetail> adminSetImageStatus(
    String imageId, {
    required int revision,
    required String status,
  }) => _adminImage('admin_set_image_status', {
    'p_image_id': imageId,
    'p_expected_revision': revision,
    'p_status': status,
  });

  @override
  Future<AdminDeleteResult> adminDeleteDraftImages(List<String> imageIds) =>
      _call('admin_delete_draft_images', {
        'p_image_ids': imageIds,
      }, AdminDeleteResult.fromJson);

  @override
  Future<ProfileOverview> getProfileOverview() =>
      _call('get_profile_overview', const {}, ProfileOverview.fromJson);

  @override
  Future<Map<String, dynamic>> exportMyData() =>
      _call('export_my_data', const {}, (json) {
        if (json is Map) return Map<String, dynamic>.from(json);
        throw const ParseError('export_my_data');
      });

  @override
  Future<void> deleteMyAccount() => _call(
    'delete_my_account',
    // The constant the server expects, whatever language the user typed.
    {'p_confirm': 'DELETE'},
    (_) {},
  );

  Future<void> _writeProfile(Map<String, dynamic> values) async {
    final write = _profileWrite;
    if (write == null) throw const UnknownGameError('no_profile_writer');
    try {
      final changed = await write(values);
      if (changed == 0) throw const NotAuthenticated();
    } on GameError {
      rethrow;
    } on Object catch (e) {
      throw GameError.fromException(e);
    }
  }

  @override
  Future<ProfileIdentity> setProfile({String? displayName, int? avatarId}) =>
      _call('set_profile', {
        'p_display_name': displayName,
        'p_avatar_id': avatarId,
      }, ProfileIdentity.fromJson);

  @override
  Future<NicknameCheck> checkNickname(String name) =>
      _call('check_nickname', {'p_name': name}, NicknameCheck.fromJson);

  @override
  Future<MyProfile?> getMyProfile() async {
    final read = _profileRead;
    if (read == null) throw const UnknownGameError('no_profile_reader');
    try {
      final row = await read();
      return row == null ? null : MyProfile.fromJson(row);
    } on GameError {
      rethrow;
    } on Object catch (e) {
      throw GameError.fromException(e);
    }
  }

  @override
  Future<void> updateProfileLocale(String languageCode) =>
      _writeProfile({'locale': languageCode});
}
