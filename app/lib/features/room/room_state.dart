import '../../core/api/game_error.dart';
import '../../core/api/models/guess_models.dart';
import '../../core/api/models/room_models.dart';
import '../../core/map/geo_point.dart';

export '../../core/api/models/room_models.dart';

/// Everything the room screens (A13.5, A13.6) need to know.
sealed class RoomState extends RoomValue {
  const RoomState();
}

/// Entering the room (first time, or again after a reload).
class RoomConnecting extends RoomState {
  const RoomConnecting({this.reconnecting = false});

  /// Several tries failed; still trying.
  final bool reconnecting;

  @override
  List<Object?> get props => [reconnecting];
}

/// A game is running in the room: the visitor waits and enters by itself when
/// the lobby opens. Nothing about the game is known here.
class RoomWaiting extends RoomState {
  const RoomWaiting({this.reconnecting = false});

  final bool reconnecting;

  @override
  List<Object?> get props => [reconnecting];
}

enum RoomRefusal { notFound, full, kicked, tooManyAttempts, inOtherRoom }

/// The room cannot be entered (now).
class RoomRefused extends RoomState {
  const RoomRefused(
    this.reason, {
    this.wasWaiting = false,
    this.retryIn,
    this.otherCode,
    this.otherPhase,
  });

  final RoomRefusal reason;

  /// The visitor had been waiting for the game to end.
  final bool wasWaiting;

  /// [RoomRefusal.tooManyAttempts]: seconds left, null when over.
  final int? retryIn;

  /// [RoomRefusal.inOtherRoom]: the room the player is still in.
  final String? otherCode;
  final RoomPhaseName? otherPhase;

  @override
  List<Object?> get props => [
    reason,
    wasWaiting,
    retryIn,
    otherCode,
    otherPhase,
  ];
}

enum RoomEnd {
  /// Removed by the owner.
  kicked,

  /// The room closed.
  closed,

  /// Left with `leave()`.
  left,

  /// Not in this room any more: left in another tab or moved to another room.
  leftElsewhere,

  /// Another account is signed in now.
  accountChanged,

  /// Signed out.
  signedOut,
}

/// The player was in the room and is out.
class RoomEnded extends RoomState {
  const RoomEnded(this.reason);

  final RoomEnd reason;

  @override
  List<Object?> get props => [reason];
}

/// Something is broken (not just the connection); `retry()` starts over.
class RoomFailed extends RoomState {
  const RoomFailed(this.error);

  final GameError error;

  @override
  List<Object?> get props => [error];
}

enum RoomLink { online, reconnecting }

/// A running action (one at a time).
enum RoomAction {
  settings,
  identity,
  ready,
  kick,
  start,
  skipResult,
  playAgain,
  leave,
}

/// Somebody who is in the room now, ready to be drawn.
class RoomPlayer extends RoomValue {
  const RoomPlayer({
    required this.seat,
    required this.joinNo,
    required this.name,
    required this.avatarId,
    required this.isGuest,
    required this.ready,
    required this.connected,
    required this.isMe,
    required this.isOwner,
  });

  final int seat;
  final int joinNo;
  final String name;
  final int avatarId;
  final bool isGuest;
  final bool ready;
  final bool connected;
  final bool isMe;
  final bool isOwner;

  @override
  List<Object?> get props => [
    seat,
    joinNo,
    name,
    avatarId,
    isGuest,
    ready,
    connected,
    isMe,
    isOwner,
  ];
}

/// Where the own guess of the open round is.
sealed class GuessProgress extends RoomValue {
  const GuessProgress();

  @override
  List<Object?> get props => const [];
}

/// Year and pin can still be changed.
class NotSent extends GuessProgress {
  const NotSent();
}

/// On its way; year and pin are locked.
class Sending extends GuessProgress {
  const Sending(this.guess, {this.retrying = false});

  final GuessEcho guess;

  /// The first try got no answer.
  final bool retrying;

  @override
  List<Object?> get props => [guess.year, guess.point, retrying];
}

/// The server has it.
class Sent extends GuessProgress {
  const Sent(this.guess);

  final GuessEcho guess;

  @override
  List<Object?> get props => [guess.year, guess.point];
}

/// The time ran out without a pin: no guess in this round.
class TimeUp extends GuessProgress {
  const TimeUp();
}

/// Own year, pin and guess of the open round.
class RoomDraft extends RoomValue {
  const RoomDraft({required this.year, required this.pin, required this.guess});

  final int year;
  final GeoPoint? pin;
  final GuessProgress guess;

  bool get canSubmit => pin != null && guess is NotSent;

  @override
  List<Object?> get props => [year, pin, guess];
}

/// In the room.
class RoomActive extends RoomState {
  const RoomActive({
    required this.roomId,
    required this.code,
    required this.kind,
    required this.maxPlayers,
    required this.settings,
    required this.mySeat,
    required this.ownerSeat,
    required this.players,
    required this.phase,
    required this.secondsLeft,
    required this.canSkip,
    required this.draft,
    required this.link,
    required this.busy,
    required this.actionError,
  });

  final String roomId;
  final String code;
  final String kind;
  final int maxPlayers;
  final RoomSettings settings;
  final int mySeat;

  /// Null while nobody is connected.
  final int? ownerSeat;

  /// Who is here now, by seat. During a game the names of the players
  /// (also of those who left) are in the phase.
  final List<RoomPlayer> players;
  final RoomPhase phase;

  /// Whole seconds until the phase ends; null in the lobby. In a round it
  /// stays at the chosen limit while the photo loads.
  final int? secondsLeft;

  /// The owner may end this result screen now.
  final bool canSkip;

  /// Only while a round is open.
  final RoomDraft? draft;

  /// Reconnecting: what is shown may be old.
  final RoomLink link;
  final RoomAction? busy;

  /// Why the last action did not work; `clearError()` removes it.
  final GameError? actionError;

  bool get isOwner => ownerSeat == mySeat;

  @override
  List<Object?> get props => [
    roomId,
    code,
    kind,
    maxPlayers,
    settings,
    mySeat,
    ownerSeat,
    players,
    phase,
    secondsLeft,
    canSkip,
    draft,
    link,
    busy,
    actionError,
  ];
}
