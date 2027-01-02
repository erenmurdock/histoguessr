import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'game_error.dart';
import 'json_reader.dart';
import 'models/game_models.dart';
import 'models/guess_models.dart';
import 'models/room_models.dart';
import 'room_api.dart';
import 'supabase_game_api.dart' show RpcInvoker;

/// [RoomApi] over Supabase RPC. No table reads: the room tables are private.
class SupabaseRoomApi implements RoomApi {
  SupabaseRoomApi(this._rpc);

  factory SupabaseRoomApi.fromClient(sb.SupabaseClient client) =>
      SupabaseRoomApi((fn, params) => client.rpc(fn, params: params));

  final RpcInvoker _rpc;

  Future<T> _call<T>(
    String function,
    Map<String, dynamic> params,
    T Function(Object? json) parse,
  ) async {
    try {
      return parse(await _rpc(function, params));
    } on Object catch (e) {
      throw GameError.fromException(e);
    }
  }

  static Map<String, dynamic> _filters(FreeGameFilters f) => {
    'p_era_ids': (f.eraIds?.isEmpty ?? true) ? null : f.eraIds,
    'p_region_id': f.regionId,
    'p_kind': f.kind,
  };

  @override
  Future<CreateReply> createRoom({
    FreeGameFilters filters = const FreeGameFilters(),
    int roundTimeLimitSeconds = 60,
    bool leaveCurrent = false,
  }) => _call('create_room', {
    ..._filters(filters),
    'p_round_time_limit_seconds': roundTimeLimitSeconds,
    'p_leave_current': leaveCurrent,
  }, CreateReply.fromJson);

  @override
  Future<JoinReply> joinRoom(String code, {bool leaveCurrent = false}) => _call(
    'join_room',
    {'p_code': code, 'p_leave_current': leaveCurrent},
    JoinReply.fromJson,
  );

  @override
  Future<RoomReply> getRoomState(
    String roomId, {
    int? knownVersion,
    bool withBell = false,
  }) => _call('get_room_state', {
    'p_room_id': roomId,
    'p_known_version': knownVersion,
    // The server has two forms; without the third name it is the older one.
    if (withBell) 'p_bell': true,
  }, RoomReply.fromJson);

  @override
  Future<RoomSnapshot> updateSettings(String roomId, RoomSettings settings) =>
      _call('update_room_settings', {
        'p_room_id': roomId,
        ..._filters(settings.filters),
        'p_round_time_limit_seconds': settings.roundTimeLimitSeconds,
      }, RoomSnapshot.fromJson);

  @override
  Future<RoomSnapshot> setIdentity(
    String roomId, {
    String? displayName,
    int? avatarId,
  }) => _call('set_room_identity', {
    'p_room_id': roomId,
    'p_display_name': displayName,
    'p_avatar_id': avatarId,
  }, RoomSnapshot.fromJson);

  @override
  Future<RoomSnapshot> setReady(String roomId, {required bool ready}) => _call(
    'set_room_ready',
    {'p_room_id': roomId, 'p_ready': ready},
    RoomSnapshot.fromJson,
  );

  @override
  Future<RoomSnapshot> kickPlayer(
    String roomId, {
    required int seat,
    required int joinNo,
  }) => _call('kick_room_player', {
    'p_room_id': roomId,
    'p_seat': seat,
    'p_join_no': joinNo,
  }, RoomSnapshot.fromJson);

  @override
  Future<void> leaveRoom(String roomId) =>
      _call('leave_room', {'p_room_id': roomId}, (json) {
        if (JsonReader.root(json).string('status') != 'left') {
          throw const ApiParseException('status', 'left');
        }
      });

  @override
  Future<RoomSnapshot> startRoom(String roomId) =>
      _call('start_room', {'p_room_id': roomId}, RoomSnapshot.fromJson);

  @override
  Future<void> submitGuess(String roomId, int round, GuessEcho? guess) => _call(
    'submit_room_guess',
    {
      'p_room_id': roomId,
      'p_round': round,
      'p_year': guess?.year,
      'p_lat': guess?.point.lat,
      'p_lng': guess?.point.lng,
    },
    (json) {
      if (!JsonReader.root(json).boolean('accepted')) {
        throw const ApiParseException('accepted', 'true');
      }
    },
  );

  @override
  Future<RoomSnapshot> skipResult(String roomId, int round) => _call(
    'skip_room_result',
    {'p_room_id': roomId, 'p_round': round},
    RoomSnapshot.fromJson,
  );

  @override
  Future<RoomSnapshot> reopenRoom(String roomId) =>
      _call('reopen_room', {'p_room_id': roomId}, RoomSnapshot.fromJson);
}
