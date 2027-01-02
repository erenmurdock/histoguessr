import 'models/game_models.dart';
import 'models/guess_models.dart';
import 'models/room_models.dart';

/// Client view of the 12 room RPCs (A13.1 - A13.3). Every failure is a
/// `GameError`; refusals of [joinRoom] and [createRoom] are answers.
///
/// Nothing here carries a time, a score or a rank: the server decides those.
abstract class RoomApi {
  /// [filters]: empty = every image. [leaveCurrent] gives up another room.
  Future<CreateReply> createRoom({
    FreeGameFilters filters = const FreeGameFilters(),
    int roundTimeLimitSeconds = 60,
    bool leaveCurrent = false,
  });

  /// Also the way back in after a reload: a member simply gets the state.
  Future<JoinReply> joinRoom(String code, {bool leaveCurrent = false});

  /// [knownVersion]: when it is still the newest, only the small
  /// [RoomUnchanged] answer comes back.
  ///
  /// [withBell] also asks for the channel the room rings on ([RoomBellInfo]).
  Future<RoomReply> getRoomState(
    String roomId, {
    int? knownVersion,
    bool withBell = false,
  });

  /// Owner, lobby. Replaces all four settings.
  Future<RoomSnapshot> updateSettings(String roomId, RoomSettings settings);

  /// Guest, lobby. Null keeps the current value.
  Future<RoomSnapshot> setIdentity(
    String roomId, {
    String? displayName,
    int? avatarId,
  });

  Future<RoomSnapshot> setReady(String roomId, {required bool ready});

  /// Owner, lobby. [joinNo] names the person, [seat] may be reused.
  Future<RoomSnapshot> kickPlayer(
    String roomId, {
    required int seat,
    required int joinNo,
  });

  /// Safe to repeat.
  Future<void> leaveRoom(String roomId);

  Future<RoomSnapshot> startRoom(String roomId);

  /// Completes when the server took the guess; says nothing about it.
  /// Null = "time is up", accepted only after the deadline.
  Future<void> submitGuess(String roomId, int round, GuessEcho? guess);

  /// Owner ends the result screen of [round].
  Future<RoomSnapshot> skipResult(String roomId, int round);

  /// Owner, from the final screen back to the lobby.
  Future<RoomSnapshot> reopenRoom(String roomId);
}
