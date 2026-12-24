import '../../core/api/game_error.dart';
import '../../core/api/models/game_models.dart';
import '../../core/api/models/guess_models.dart';
import '../../core/api/models/round_models.dart';
import '../../core/map/geo_point.dart';

enum GuessPhase {
  /// Waiting for `resume_game` / the first `start_round`.
  loading,

  /// A round is open and the player can act.
  playing,

  /// `submit_guess` is in flight.
  submitting,

  /// Round finished: [GuessState.result] (or the time-up view when null).
  result,

  /// `start_round` said the game is over.
  finished,

  /// Loading failed; [GuessState.error] + retry.
  failed,
}

const Object _unset = Object();

/// Immutable state of the guess screen.
class GuessState {
  const GuessState({
    this.phase = GuessPhase.loading,
    this.meta,
    this.round,
    this.game,
    this.year = defaultYear,
    this.pin,
    this.hints = const [],
    this.remaining,
    this.result,
    this.error,
    this.actionError,
    this.revealingHint = false,
    this.advancing = false,
    this.resultRestored = false,
  });

  static const int defaultYear = 1900;
  static const int maxHints = 3;

  final GuessPhase phase;
  final GameMeta? meta;
  final RoundView? round;
  final GameSummary? game;
  final int year;
  final GeoPoint? pin;
  final List<HintCard> hints;

  /// Time left in the round; null when untimed.
  final Duration? remaining;

  /// Server result of the round; null in [GuessPhase.result] means the round
  /// was closed by time (0 points, no answer shown).
  final GuessResult? result;

  /// Why loading failed ([GuessPhase.failed]).
  final GameError? error;

  /// Non-fatal error of the last action (hint, submit), shown inline.
  final GameError? actionError;
  final bool revealingHint;

  /// "Next round" was pressed and `start_round` is in flight (A12.3): the
  /// phase stays [GuessPhase.result] while the film slides.
  final bool advancing;

  /// The result came back with `resume_game` (page reload, A11.1), not from
  /// this page's own submission: it is shown at its end state at once, no
  /// result sequence (A12.3).
  final bool resultRestored;

  bool get isTimed => round?.deadlineAt != null;

  /// Hints shown in the round result: every card of the image once the round
  /// is closed (A11.1), or the ones revealed during the round when the server
  /// sent none (older server).
  List<HintCard> get resultHints {
    final all = result?.allHints ?? const <HintCard>[];
    return all.isNotEmpty ? all : hints;
  }

  bool get canRevealHint =>
      phase == GuessPhase.playing &&
      !revealingHint &&
      (round?.hintsAvailable ?? 0) > 0 &&
      hints.length < maxHints;

  bool get showHintButton => (round?.hintsAvailable ?? 0) > 0;

  bool get canSubmit => phase == GuessPhase.playing && pin != null;

  bool get isLastRound {
    final r = round;
    final g = game;
    return r != null && g != null && r.roundNumber >= g.roundCount;
  }

  GuessState copyWith({
    GuessPhase? phase,
    GameMeta? meta,
    Object? round = _unset,
    Object? game = _unset,
    int? year,
    Object? pin = _unset,
    List<HintCard>? hints,
    Object? remaining = _unset,
    Object? result = _unset,
    Object? error = _unset,
    Object? actionError = _unset,
    bool? revealingHint,
    bool? advancing,
    bool? resultRestored,
  }) {
    return GuessState(
      phase: phase ?? this.phase,
      meta: meta ?? this.meta,
      round: identical(round, _unset) ? this.round : round as RoundView?,
      game: identical(game, _unset) ? this.game : game as GameSummary?,
      year: year ?? this.year,
      pin: identical(pin, _unset) ? this.pin : pin as GeoPoint?,
      hints: hints ?? this.hints,
      remaining: identical(remaining, _unset)
          ? this.remaining
          : remaining as Duration?,
      result: identical(result, _unset) ? this.result : result as GuessResult?,
      error: identical(error, _unset) ? this.error : error as GameError?,
      actionError: identical(actionError, _unset)
          ? this.actionError
          : actionError as GameError?,
      revealingHint: revealingHint ?? this.revealingHint,
      advancing: advancing ?? this.advancing,
      resultRestored: resultRestored ?? this.resultRestored,
    );
  }
}
