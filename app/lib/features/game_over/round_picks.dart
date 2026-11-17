/// Best and hardest round of a game (A5.5). Pure logic.
library;

class RoundPicks {
  const RoundPicks({required this.bestIndex, required this.hardestIndex});

  /// Index of the round with the highest score (first one on a tie).
  final int bestIndex;

  /// Index of the round with the lowest score (first one on a tie); null when
  /// every round scored the same (nothing stands out) or there is one round.
  final int? hardestIndex;
}

/// Null for an empty list.
RoundPicks? pickBestAndHardest(List<int> roundScores) {
  if (roundScores.isEmpty) return null;
  var best = 0;
  var worst = 0;
  for (var i = 1; i < roundScores.length; i++) {
    if (roundScores[i] > roundScores[best]) best = i;
    if (roundScores[i] < roundScores[worst]) worst = i;
  }
  final allEqual = roundScores[best] == roundScores[worst];
  return RoundPicks(bestIndex: best, hardestIndex: allEqual ? null : worst);
}
