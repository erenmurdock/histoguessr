import '../room_state.dart';

/// Somebody who plays (or played) this game, whether or not they are still
/// here.
class RoomFace {
  const RoomFace({
    required this.seat,
    required this.name,
    required this.avatarId,
    required this.isMe,
    required this.left,
    required this.connected,
  });

  final int seat;
  final String name;
  final int avatarId;
  final bool isMe;
  final bool left;
  final bool connected;

  bool get here => !left && connected;
}

/// The players of the game by seat. A seat may be taken again by somebody
/// else after the game, so who is here counts only for who did not leave.
Map<int, RoomFace> roomFaces(RoomActive room, RoomGamePhase phase) {
  final here = {for (final p in room.players) p.seat: p};
  return {
    for (final p in phase.players)
      p.seat: RoomFace(
        seat: p.seat,
        name: p.displayName,
        avatarId: p.avatarId,
        isMe: p.seat == room.mySeat,
        left: p.left,
        connected: here[p.seat]?.connected ?? false,
      ),
  };
}

/// One row of the ranking after a round.
class RoomRankRow {
  const RoomRankRow({
    required this.face,
    required this.rank,
    required this.total,
    required this.gained,
    required this.moved,
    required this.guessed,
    required this.distanceKm,
  });

  final RoomFace face;
  final int rank;
  final int total;
  final int gained;

  /// Places won (+) or lost (−) in this round; null after the first round.
  final int? moved;
  final bool guessed;
  final double? distanceKm;
}

List<RoomRankRow> rankAfterRound(RoomActive room, ResultPhase phase) {
  final faces = roomFaces(room, phase);
  final results = {for (final r in phase.results) r.seat: r};
  return [
    for (final s in phase.standings)
      if (faces[s.seat] case final face?)
        RoomRankRow(
          face: face,
          rank: s.rank,
          total: s.totalScore,
          gained: results[s.seat]?.roundScore ?? 0,
          moved: s.previousRank == null ? null : s.previousRank! - s.rank,
          guessed: results[s.seat]?.guess != null,
          distanceKm: results[s.seat]?.distanceKm,
        ),
  ];
}

/// One place of the final ranking.
class RoomFinal {
  const RoomFinal({
    required this.face,
    required this.rank,
    required this.total,
  });

  final RoomFace face;
  final int rank;
  final int total;
}

List<RoomFinal> finalRanking(RoomActive room, FinishedPhase phase) {
  final faces = roomFaces(room, phase);
  return [
    for (final s in phase.standings)
      if (faces[s.seat] case final face?)
        RoomFinal(face: face, rank: s.rank, total: s.totalScore),
  ];
}

/// The first three in the order they stand: second, first, third.
List<RoomFinal> podiumOrder(List<RoomFinal> ranking) => [
  if (ranking.length > 1) ranking[1],
  if (ranking.isNotEmpty) ranking[0],
  if (ranking.length > 2) ranking[2],
];

/// What stands beside the podium.
enum BesidePodium {
  /// Places from the fourth on.
  rest,

  /// Everybody: too few people would leave the list nearly empty.
  everybody,

  /// The five rounds: the podium already shows everybody.
  rounds,
}

BesidePodium besidePodium(int players) => players <= 3
    ? BesidePodium.rounds
    : players <= 6
    ? BesidePodium.everybody
    : BesidePodium.rest;

/// Who had the most points in [round]; empty when nobody had any.
List<int> roundWinners(RoomRound round) {
  final best = round.results.fold(
    0,
    (a, r) => r.roundScore > a ? r.roundScore : a,
  );
  return [
    if (best > 0)
      for (final r in round.results)
        if (r.roundScore == best) r.seat,
  ];
}
