import '../../../core/api/models/room_models.dart';

/// What somebody was best at in a game (A13.6), in the order they are given
/// out.
enum RoomTitle {
  /// Most points for the year.
  timeTraveler,

  /// Most points for the place.
  compass,

  /// The single closest guess.
  sharpshooter,

  /// The shortest total time.
  lightning,

  /// Climbed the most places.
  comeback,

  /// Rounds closest to each other.
  steady,
}

/// At most one title per seat and one seat per title.
///
/// A title is always true: only somebody who really was the best gets it. If
/// the best already has another one, it is given to nobody. Equal bests: the
/// highest ranked one without a title. Who left gets none.
Map<int, RoomTitle> awardTitles(FinishedPhase game) {
  final left = {
    for (final p in game.players)
      if (p.left) p.seat,
  };
  final seats = [
    for (final s in game.standings)
      if (!left.contains(s.seat)) s.seat,
  ];
  if (seats.length < 2) return const {};

  final results = {
    for (final seat in seats)
      seat: [
        for (final r in game.rounds)
          for (final x in r.results)
            if (x.seat == seat) x,
      ],
  };
  Iterable<RoomResult> guessed(int seat) =>
      results[seat]!.where((r) => r.guess != null);
  bool everyRound(int seat) =>
      guessed(seat).length == game.roundCount && game.roundCount > 0;

  final given = <int, RoomTitle>{};

  /// [value]: higher is better, null = not a candidate.
  void give(RoomTitle title, num? Function(int seat) value) {
    final values = {for (final seat in seats) seat: ?value(seat)};
    if (values.isEmpty) return;
    final best = values.values.reduce((a, b) => a > b ? a : b);
    for (final seat in seats) {
      if (values[seat] == best && !given.containsKey(seat)) {
        given[seat] = title;
        return;
      }
    }
  }

  num? points(int seat, int Function(RoomResult r) of) {
    final sum = results[seat]!.fold(0, (a, r) => a + of(r));
    return sum > 0 ? sum : null;
  }

  give(RoomTitle.timeTraveler, (s) => points(s, (r) => r.yearScore));
  give(RoomTitle.compass, (s) => points(s, (r) => r.locationScore));
  give(RoomTitle.sharpshooter, (s) {
    final km = guessed(s).map((r) => r.distanceKm).nonNulls;
    return km.isEmpty ? null : -km.reduce((a, b) => a < b ? a : b);
  });
  give(RoomTitle.lightning, (s) {
    if (!everyRound(s)) return null;
    return -results[s]!.fold(0, (a, r) => a + (r.timeMs ?? 0));
  });
  final climbed = _climbed(game);
  give(RoomTitle.comeback, (s) => (climbed[s] ?? 0) >= 2 ? climbed[s] : null);
  give(RoomTitle.steady, (s) {
    if (!everyRound(s)) return null;
    final scores = results[s]!.map((r) => r.roundScore);
    return scores.reduce((a, b) => a < b ? a : b) -
        scores.reduce((a, b) => a > b ? a : b);
  });
  return given;
}

/// Places between the worst rank after any round and the final one.
Map<int, int> _climbed(FinishedPhase game) {
  final score = {for (final p in game.players) p.seat: 0};
  final time = {for (final p in game.players) p.seat: 0};
  final worst = <int, int>{};
  for (final round in game.rounds) {
    for (final r in round.results) {
      score[r.seat] = (score[r.seat] ?? 0) + r.roundScore;
      time[r.seat] = (time[r.seat] ?? 0) + (r.timeMs ?? 0);
    }
    for (final seat in score.keys) {
      final ahead = score.keys
          .where(
            (o) =>
                score[o]! > score[seat]! ||
                score[o] == score[seat] && time[o]! < time[seat]!,
          )
          .length;
      if (ahead + 1 > (worst[seat] ?? 0)) worst[seat] = ahead + 1;
    }
  }
  return {
    for (final s in game.standings) s.seat: (worst[s.seat] ?? s.rank) - s.rank,
  };
}
