import '../../core/api/models/room_models.dart';

/// All waiting times of the room client.
abstract final class RoomTimes {
  /// Normal pace; the slower one while the bell is connected.
  static const poll = Duration(seconds: 2);
  static const pollWithBell = Duration(seconds: 10);

  /// A version that was read should have rung by then, or the bell is deaf.
  static const ringPatience = Duration(seconds: 3);

  /// After a refused channel: the next try, and the pause after
  /// [bellRefusals] in a row.
  static const bellRetry = Duration(seconds: 2);
  static const bellRefusals = 3;
  static const bellPause = Duration(seconds: 60);

  /// Pace around a written moment until the phase moves.
  static const boundaryPoll = Duration(milliseconds: 500);
  static const boundaryPatience = Duration(seconds: 2);

  /// `private.room_guess_grace()`: the server still takes a guess this long
  /// after the deadline. Not in any answer, so it is repeated here.
  static const guessGrace = Duration(seconds: 2);

  /// A visitor waiting for the running game to end.
  static const waitingPoll = Duration(seconds: 5);

  /// After a failed read; the last one repeats.
  static const backOff = [
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 8),
  ];

  /// An unanswered read / action counts as lost after this.
  static const readTimeout = Duration(seconds: 6);
  static const actionTimeout = Duration(seconds: 10);

  /// The empty "time is up" notice waits a little after the deadline: a
  /// second tab that does have a pin comes first.
  static const emptyGuessDelay = Duration(milliseconds: 300);

  /// The same guess again: after an error, without any answer, and without an
  /// answer in the last moments.
  static const guessRetry = [
    Duration(milliseconds: 500),
    Duration(seconds: 1),
    Duration(seconds: 2),
  ];
  static const guessUnanswered = Duration(seconds: 3);
  static const guessUnansweredAtEnd = Duration(milliseconds: 700);
}

DateTime _earlier(DateTime a, DateTime b) => a.isBefore(b) ? a : b;

/// Whether the server may end this round before its time although somebody
/// still has to guess: it does when everybody missing also let the round
/// before go by and is not seen any more. Nobody's action tells when that
/// happens, so the slow pace of the bell would notice it up to 10 s late.
///
/// [missedLast]: seats without a guess in the round before; null = unknown.
bool mayCloseEarly(PlayingPhase phase, Set<int>? missedLast) {
  if (phase.roundNumber == 1 || phase.submittedSeats.isEmpty) return false;
  if (missedLast == null) return true;
  return phase.players
      .where((p) => !p.left && !phase.submittedSeats.contains(p.seat))
      .every((p) => missedLast.contains(p.seat));
}

/// When to read the state again, given when it was last asked for
/// ([lastRead], server time). Exactly at a written moment; every 500 ms while
/// that moment has passed and the phase has not moved; else at normal pace.
DateTime nextRoomRead(
  RoomPhase phase,
  DateTime lastRead, {
  bool bellConnected = false,
}) {
  final normal = lastRead.add(
    bellConnected ? RoomTimes.pollWithBell : RoomTimes.poll,
  );
  final moments = switch (phase) {
    LobbyPhase() => const <DateTime>[],
    CountdownPhase(:final startsAt) => [startsAt],
    PlayingPhase(:final deadlineAt) => [
      deadlineAt,
      deadlineAt.add(RoomTimes.guessGrace),
    ],
    ResultPhase(:final endsAt) => [endsAt],
    FinishedPhase(:final endsAt) => [endsAt],
  };
  if (moments.isEmpty) return normal;
  final soon = lastRead.isBefore(moments.first)
      ? normal
      : lastRead.isBefore(moments.last.add(RoomTimes.boundaryPatience))
      ? lastRead.add(RoomTimes.boundaryPoll)
      : normal;
  for (final m in moments) {
    if (lastRead.isBefore(m)) return _earlier(soon, m);
  }
  return soon;
}
