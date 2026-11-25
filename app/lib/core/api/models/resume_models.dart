import '../json_reader.dart';
import 'game_models.dart';
import 'guess_models.dart';
import 'round_models.dart';

/// `resume_game` result (A11.1): the state of the player's own game when a
/// page opens. Answer data exists ONLY in [ResumeResult] (a closed round).
sealed class GameResume {
  const GameResume(this.game);

  final GameSummary game;

  factory GameResume.fromJson(Object? json) {
    final r = JsonReader.root(json);
    final game = GameSummary.fromJson(r.object('game'));
    final state = r.string('state');
    return switch (state) {
      'open' => ResumeOpen(
        RoundStart(game: game, round: RoundView.fromJson(r.object('round'))),
      ),
      'result' => ResumeResult(
        game: game,
        round: RoundView.fromJson(r.object('round')),
        result: GuessResult.fromReader(r.object('result')),
      ),
      'no_round' => ResumeNoRound(game),
      'completed' => ResumeCompleted(game),
      'abandoned' => ResumeAbandoned(game),
      _ => throw const ApiParseException(
        'state',
        'open | result | no_round | completed | abandoned',
      ),
    };
  }
}

/// The last round is still open: same shape as a `start_round` resume.
final class ResumeOpen extends GameResume {
  ResumeOpen(this.start) : super(start.game);

  final RoundStart start;
}

/// The last round is closed (guessed or timed out): its full result.
final class ResumeResult extends GameResume {
  const ResumeResult({
    required GameSummary game,
    required this.round,
    required this.result,
  }) : super(game);

  final RoundView round;
  final GuessResult result;
}

/// The game has no round yet: the caller starts one.
final class ResumeNoRound extends GameResume {
  const ResumeNoRound(super.game);
}

/// The game is over: the Game Over view (get_game_summary).
final class ResumeCompleted extends GameResume {
  const ResumeCompleted(super.game);
}

/// The game was replaced by a newer Free Play game: no round data.
final class ResumeAbandoned extends GameResume {
  const ResumeAbandoned(super.game);
}
