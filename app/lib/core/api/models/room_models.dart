import 'package:flutter/foundation.dart' show listEquals;

import '../../map/geo_point.dart';
import '../json_reader.dart';
import 'game_models.dart';
import 'guess_models.dart';
import 'round_models.dart';

/// Answers of the room RPCs (A13.1 - A13.3). Each phase is its own type, so a
/// screen cannot read an answer or a score that does not exist yet:
/// [PlayingPhase] has no such field, and extra keys are never kept.

/// Equality over [props]; the tests also walk [props] to look for leaks.
abstract class RoomValue {
  const RoomValue();

  List<Object?> get props;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! RoomValue || other.runtimeType != runtimeType) return false;
    final a = props, b = other.props;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final x = a[i], y = b[i];
      if (x is List && y is List ? !listEquals(x, y) : x != y) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll([
    runtimeType,
    for (final p in props) p is List ? Object.hashAll(p) : p,
  ]);

  @override
  String toString() => '$runtimeType$props';
}

/// Where a room is, without its content.
enum RoomPhaseName {
  lobby,
  countdown,
  playing,
  result,
  finished;

  static RoomPhaseName fromJson(JsonReader r) {
    final wire = r.string('phase');
    for (final p in values) {
      if (p.name == wire) return p;
    }
    throw ApiParseException(
      r.path.isEmpty ? 'phase' : '${r.path}.phase',
      'bilinen evre',
    );
  }
}

/// The four settings the owner chooses.
class RoomSettings extends RoomValue {
  const RoomSettings({
    this.filters = const FreeGameFilters(),
    this.roundTimeLimitSeconds = 60,
  });

  factory RoomSettings.fromJson(JsonReader r) => RoomSettings(
    filters: FreeGameFilters.fromJson(r),
    roundTimeLimitSeconds: r.integer('round_time_limit_seconds'),
  );

  /// Empty era list = all eras; null region / kind = no limit.
  final FreeGameFilters filters;

  /// 30, 60 or 120.
  final int roundTimeLimitSeconds;

  @override
  List<Object?> get props => [
    filters.eraIds ?? const <String>[],
    filters.regionId,
    filters.kind,
    roundTimeLimitSeconds,
  ];
}

/// Somebody who is in the room right now.
class RoomMember extends RoomValue {
  const RoomMember({
    required this.seat,
    required this.joinNo,
    required this.displayName,
    required this.avatarId,
    required this.isGuest,
    required this.ready,
  });

  factory RoomMember.fromJson(JsonReader r) => RoomMember(
    seat: r.integer('seat'),
    joinNo: r.integer('join_no'),
    displayName: r.string('display_name'),
    avatarId: r.integer('avatar_id'),
    isGuest: r.boolean('is_guest'),
    ready: r.boolean('ready'),
  );

  /// 1-10; reused after somebody leaves.
  final int seat;

  /// Never reused: seat + joinNo names one person.
  final int joinNo;
  final String displayName;
  final int avatarId;
  final bool isGuest;
  final bool ready;

  @override
  List<Object?> get props => [
    seat,
    joinNo,
    displayName,
    avatarId,
    isGuest,
    ready,
  ];
}

/// A player of the running or finished game (names come from here: the list
/// still has the people who left).
class RoomGamePlayer extends RoomValue {
  const RoomGamePlayer({
    required this.seat,
    required this.displayName,
    required this.avatarId,
    required this.isGuest,
    required this.left,
  });

  factory RoomGamePlayer.fromJson(JsonReader r) => RoomGamePlayer(
    seat: r.integer('seat'),
    displayName: r.string('display_name'),
    avatarId: r.integer('avatar_id'),
    isGuest: r.boolean('is_guest'),
    left: r.boolean('left'),
  );

  final int seat;
  final String displayName;
  final int avatarId;
  final bool isGuest;
  final bool left;

  @override
  List<Object?> get props => [seat, displayName, avatarId, isGuest, left];
}

/// One line of the ranking.
class RoomStanding extends RoomValue {
  const RoomStanding({
    required this.seat,
    required this.totalScore,
    required this.rank,
    this.previousRank,
    this.timeMs,
  });

  factory RoomStanding.fromJson(JsonReader r) => RoomStanding(
    seat: r.integer('seat'),
    totalScore: r.integer('total_score'),
    rank: r.integer('rank'),
    previousRank: r.optInteger('previous_rank'),
    timeMs: r.optInteger('time_ms'),
  );

  final int seat;
  final int totalScore;

  /// Equal points and equal time share a rank.
  final int rank;

  /// Result phase only; null in round 1.
  final int? previousRank;

  /// Final screen only: total time used.
  final int? timeMs;

  @override
  List<Object?> get props => [seat, totalScore, rank, previousRank, timeMs];
}

/// What the player sent in the open round. [guess] null = the empty
/// "time is up" notice.
class RoomSubmission extends RoomValue {
  const RoomSubmission(this.guess);

  final GuessEcho? guess;

  @override
  List<Object?> get props => [guess?.year, guess?.point.lat, guess?.point.lng];
}

GuessEcho _guess(JsonReader r) => GuessEcho(
  year: r.integer('year'),
  point: GeoPoint(r.number('lat'), r.number('lng')),
);

/// One player's guess and score of a CLOSED round.
class RoomResult extends RoomValue {
  const RoomResult({
    required this.seat,
    required this.guess,
    required this.timedOut,
    required this.yearScore,
    required this.locationScore,
    required this.roundScore,
    required this.yearError,
    required this.distanceKm,
    this.timeMs,
  });

  factory RoomResult.fromJson(JsonReader r) {
    final guess = r.optObject('guess');
    return RoomResult(
      seat: r.integer('seat'),
      guess: guess == null ? null : _guess(guess),
      timedOut: r.boolean('timed_out'),
      yearScore: r.integer('year_score'),
      locationScore: r.integer('location_score'),
      roundScore: r.integer('round_score'),
      yearError: r.optNumber('year_error'),
      distanceKm: r.optNumber('distance_km'),
      timeMs: r.optInteger('time_ms'),
    );
  }

  final int seat;

  /// Null = no guess.
  final GuessEcho? guess;
  final bool timedOut;
  final int yearScore;
  final int locationScore;
  final int roundScore;
  final double? yearError;
  final double? distanceKm;

  /// Final screen only.
  final int? timeMs;

  @override
  List<Object?> get props => [
    seat,
    guess?.year,
    guess?.point,
    timedOut,
    yearScore,
    locationScore,
    roundScore,
    yearError,
    distanceKm,
    timeMs,
  ];
}

RoundAnswer? _answer(JsonReader r) {
  final answer = r.optObject('answer');
  return answer == null ? null : RoundAnswer.fromJson(answer);
}

List<RoomResult> _results(JsonReader r) => [
  for (final x in r.objects('results')) RoomResult.fromJson(x),
];

List<RoomStanding> _standings(JsonReader r) => [
  for (final x in r.objects('standings')) RoomStanding.fromJson(x),
];

/// A played round on the final screen.
class RoomRound extends RoomValue {
  const RoomRound({
    required this.roundNumber,
    required this.image,
    required this.story,
    required this.answer,
    required this.results,
    required this.closestSeats,
  });

  factory RoomRound.fromJson(JsonReader r) {
    final story = r.optObject('story');
    return RoomRound(
      roundNumber: r.integer('round_number'),
      image: RoundImage.fromJson(r.object('image')),
      story: story == null ? null : RoundStory.fromJson(story),
      answer: _answer(r),
      results: _results(r),
      closestSeats: r.integers('closest_seats'),
    );
  }

  final int roundNumber;
  final RoundImage image;
  final RoundStory? story;

  /// See [ResultPhase.answer].
  final RoundAnswer? answer;
  final List<RoomResult> results;
  final List<int> closestSeats;

  @override
  List<Object?> get props => [
    roundNumber,
    image,
    story,
    answer,
    results,
    closestSeats,
  ];
}

/// Phase of a room with exactly what the server shows in it.
sealed class RoomPhase extends RoomValue {
  const RoomPhase();

  RoomPhaseName get name;
}

class LobbyPhase extends RoomPhase {
  const LobbyPhase();

  @override
  RoomPhaseName get name => RoomPhaseName.lobby;

  @override
  List<Object?> get props => const [];
}

/// Every phase that belongs to a game.
sealed class RoomGamePhase extends RoomPhase {
  RoomGamePhase._(JsonReader game)
    : gameNo = game.integer('game_no'),
      roundCount = game.integer('round_count'),
      players = [
        for (final p in game.objects('players')) RoomGamePlayer.fromJson(p),
      ];

  /// 1 for the first game in this room.
  final int gameNo;
  final int roundCount;
  final List<RoomGamePlayer> players;

  @override
  List<Object?> get props => [gameNo, roundCount, players];
}

class CountdownPhase extends RoomGamePhase {
  CountdownPhase._(super.game)
    : startsAt = game.dateTime('starts_at'),
      super._();

  /// Round 1 opens here.
  final DateTime startsAt;

  @override
  RoomPhaseName get name => RoomPhaseName.countdown;

  @override
  List<Object?> get props => [...super.props, startsAt];
}

/// An open round. There is no field for its answer or its scores.
class PlayingPhase extends RoomGamePhase {
  PlayingPhase._(super.game)
    : roundNumber = game.integer('round_number'),
      image = RoundImage.fromJson(game.object('image')),
      startedAt = game.dateTime('started_at'),
      deadlineAt = game.dateTime('deadline_at'),
      submittedSeats = game.integers('submitted_seats'),
      mySubmission = _mine(game),
      standings = _standings(game),
      super._();

  static RoomSubmission? _mine(JsonReader game) {
    final mine = game.optObject('my_guess');
    if (mine == null) return null;
    // All three are null after the empty notice; anything else is a guess.
    final empty =
        mine.optInteger('year') == null &&
        mine.optNumber('lat') == null &&
        mine.optNumber('lng') == null;
    return RoomSubmission(empty ? null : _guess(mine));
  }

  final int roundNumber;
  final RoundImage image;
  final DateTime startedAt;

  /// Includes the 3 s allowance for loading the photo.
  final DateTime deadlineAt;
  final List<int> submittedSeats;

  /// Null = nothing sent yet.
  final RoomSubmission? mySubmission;

  /// After the EARLIER rounds; empty in round 1.
  final List<RoomStanding> standings;

  @override
  RoomPhaseName get name => RoomPhaseName.playing;

  @override
  List<Object?> get props => [
    ...super.props,
    roundNumber,
    image,
    startedAt,
    deadlineAt,
    submittedSeats,
    mySubmission,
    standings,
  ];
}

class ResultPhase extends RoomGamePhase {
  ResultPhase._(super.game)
    : roundNumber = game.integer('round_number'),
      image = RoundImage.fromJson(game.object('image')),
      skipFrom = game.dateTime('skip_from'),
      endsAt = game.dateTime('ends_at'),
      answer = _answer(game),
      results = _results(game),
      closestSeats = game.integers('closest_seats'),
      standings = _standings(game),
      super._();

  final int roundNumber;
  final RoundImage image;

  /// The owner may go on from here.
  final DateTime skipFrom;
  final DateTime endsAt;

  /// Null only when the answer row was removed by hand on the server.
  final RoundAnswer? answer;
  final List<RoomResult> results;
  final List<int> closestSeats;
  final List<RoomStanding> standings;

  @override
  RoomPhaseName get name => RoomPhaseName.result;

  @override
  List<Object?> get props => [
    ...super.props,
    roundNumber,
    image,
    skipFrom,
    endsAt,
    answer,
    results,
    closestSeats,
    standings,
  ];
}

class FinishedPhase extends RoomGamePhase {
  FinishedPhase._(super.game)
    : endsAt = game.dateTime('ends_at'),
      rounds = [for (final x in game.objects('rounds')) RoomRound.fromJson(x)],
      standings = _standings(game),
      super._();

  /// The room closes here.
  final DateTime endsAt;
  final List<RoomRound> rounds;
  final List<RoomStanding> standings;

  @override
  RoomPhaseName get name => RoomPhaseName.finished;

  @override
  List<Object?> get props => [...super.props, endsAt, rounds, standings];
}

/// Answer of `get_room_state`.
sealed class RoomReply extends RoomValue {
  const RoomReply();

  static RoomReply fromJson(Object? json) {
    final r = JsonReader.root(json);
    return switch (r.string('status')) {
      'kicked' => const RoomKicked(),
      'closed' => const RoomClosed(),
      'ok' when r.boolean('unchanged') => RoomUnchanged(
        version: r.integer('version'),
        serverNow: r.dateTime('server_now'),
        connected: r.integers('connected'),
        bell: r.optString('bell'),
      ),
      'ok' => RoomSnapshot._(r),
      _ => throw const ApiParseException('status', 'bilinen durum'),
    };
  }
}

/// The owner removed the player from this room.
class RoomKicked extends RoomReply {
  const RoomKicked();

  @override
  List<Object?> get props => const [];
}

/// The room was closed while the player was in it.
class RoomClosed extends RoomReply {
  const RoomClosed();

  @override
  List<Object?> get props => const [];
}

/// Where the room rings (A13.7). The name lets a member listen, so it is not
/// part of `props` (equality, `toString`, the room's screens).
sealed class RoomBellInfo {
  DateTime get serverNow;

  /// Null = no bell now, or it was not asked for.
  String? get bell;
}

/// The known version is still the newest one.
class RoomUnchanged extends RoomReply implements RoomBellInfo {
  const RoomUnchanged({
    required this.version,
    required this.serverNow,
    required this.connected,
    this.bell,
  });

  final int version;
  @override
  final DateTime serverNow;

  /// Seats seen in the last 25 s.
  final List<int> connected;

  @override
  final String? bell;

  @override
  List<Object?> get props => [version, serverNow, connected];
}

/// The full state of a room for one member.
class RoomSnapshot extends RoomReply implements RoomBellInfo {
  RoomSnapshot._(JsonReader r)
    : version = r.integer('version'),
      serverNow = r.dateTime('server_now'),
      connected = r.integers('connected'),
      bell = r.optString('bell'),
      roomId = r.object('room').string('room_id'),
      code = r.object('room').string('code'),
      kind = r.object('room').string('kind'),
      maxPlayers = r.object('room').integer('max_players'),
      ownerSeat = r.object('room').optInteger('owner_seat'),
      settings = RoomSettings.fromJson(r.object('room').object('settings')),
      mySeat = r.object('me').integer('seat'),
      players = [for (final p in r.objects('players')) RoomMember.fromJson(p)],
      phase = switch (RoomPhaseName.fromJson(r.object('room'))) {
        RoomPhaseName.lobby => const LobbyPhase(),
        RoomPhaseName.countdown => CountdownPhase._(r.object('game')),
        RoomPhaseName.playing => PlayingPhase._(r.object('game')),
        RoomPhaseName.result => ResultPhase._(r.object('game')),
        RoomPhaseName.finished => FinishedPhase._(r.object('game')),
      };

  /// The answer of an action: always the full state.
  static RoomSnapshot fromJson(Object? json) {
    final reply = RoomReply.fromJson(json);
    if (reply is RoomSnapshot) return reply;
    throw const ApiParseException('(kök)', 'oda durumu');
  }

  /// Grows with every change of the room.
  final int version;
  @override
  final DateTime serverNow;
  final List<int> connected;

  @override
  final String? bell;
  final String roomId;
  final String code;

  /// `party` (invite code); other kinds come later.
  final String kind;
  final int maxPlayers;

  /// Null while nobody is connected.
  final int? ownerSeat;
  final RoomSettings settings;
  final int mySeat;
  final List<RoomMember> players;
  final RoomPhase phase;

  @override
  List<Object?> get props => [
    version,
    serverNow,
    connected,
    roomId,
    code,
    kind,
    maxPlayers,
    ownerSeat,
    settings,
    mySeat,
    players,
    phase,
  ];
}

/// Answer of `join_room`: every refusal is a type of its own.
sealed class JoinReply extends RoomValue {
  const JoinReply();

  static JoinReply fromJson(Object? json) {
    final r = JsonReader.root(json);
    return switch (r.string('status')) {
      'ok' => JoinEntered(RoomSnapshot.fromJson(json)),
      'not_found' => const JoinNotFound(),
      'too_many_attempts' => JoinTooManyAttempts(
        Duration(seconds: r.integer('retry_after_seconds')),
      ),
      'kicked' => const JoinKicked(),
      'in_progress' => const JoinInProgress(),
      'full' => const JoinFull(),
      'in_other_room' => JoinInOtherRoom(
        code: r.string('code'),
        phase: RoomPhaseName.fromJson(r),
      ),
      _ => throw const ApiParseException('status', 'bilinen durum'),
    };
  }

  @override
  List<Object?> get props => const [];
}

class JoinEntered extends JoinReply {
  const JoinEntered(this.snapshot);

  final RoomSnapshot snapshot;

  @override
  List<Object?> get props => [snapshot];
}

/// Unknown code, or a room that is closed.
class JoinNotFound extends JoinReply {
  const JoinNotFound();
}

class JoinTooManyAttempts extends JoinReply {
  const JoinTooManyAttempts(this.retryAfter);

  final Duration retryAfter;

  @override
  List<Object?> get props => [retryAfter];
}

class JoinKicked extends JoinReply {
  const JoinKicked();
}

/// A game is running; the door opens again in the lobby.
class JoinInProgress extends JoinReply {
  const JoinInProgress();
}

class JoinFull extends JoinReply {
  const JoinFull();
}

/// The player is still in another room.
class JoinInOtherRoom extends JoinReply {
  const JoinInOtherRoom({required this.code, required this.phase});

  final String code;
  final RoomPhaseName phase;

  @override
  List<Object?> get props => [code, phase];
}

/// Answer of `create_room`.
sealed class CreateReply extends RoomValue {
  const CreateReply();

  static CreateReply fromJson(Object? json) {
    final r = JsonReader.root(json);
    return switch (r.string('status')) {
      'ok' => RoomCreated(RoomSnapshot.fromJson(json)),
      'in_other_room' => CreateInOtherRoom(
        code: r.string('code'),
        phase: RoomPhaseName.fromJson(r),
      ),
      _ => throw const ApiParseException('status', 'bilinen durum'),
    };
  }
}

class RoomCreated extends CreateReply {
  const RoomCreated(this.snapshot);

  final RoomSnapshot snapshot;

  @override
  List<Object?> get props => [snapshot];
}

class CreateInOtherRoom extends CreateReply {
  const CreateInOtherRoom({required this.code, required this.phase});

  final String code;
  final RoomPhaseName phase;

  @override
  List<Object?> get props => [code, phase];
}
