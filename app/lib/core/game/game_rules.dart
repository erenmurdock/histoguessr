/// Fixed game rules the client shows in texts. The server owns the real
/// values (A3.1 / A3.2: `private.score_round`); these only mirror them for
/// display and must change together with a scoring migration.
abstract final class GameRules {
  /// Points taken off a round's score per revealed hint.
  static const int hintPenaltyPoints = 500;

  /// Most hints a round offers.
  static const int maxHints = 3;
}
