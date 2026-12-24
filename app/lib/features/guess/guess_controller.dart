import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/game_api.dart';
import '../../core/api/game_error.dart';
import '../../core/api/models/game_models.dart';
import '../../core/api/models/resume_models.dart';
import '../../core/api/models/round_models.dart';
import '../../core/map/geo_point.dart';
import '../../core/providers.dart';
import 'guess_providers.dart';
import 'guess_state.dart';

/// One provider per game: `ref.watch(guessControllerProvider(gameId))`.
final guessControllerProvider =
    NotifierProvider.family<GuessController, GuessState, String>(
      GuessController.new,
    );

/// Logic of the guess screen: loading/resuming a round, the countdown, hints,
/// submitting (including the automatic time-up submission) and moving on.
///
/// Time: the deadline is compared against `clock() + offset`, where the
/// offset (`server_now - clock()`) is recomputed from EVERY `start_round`
/// response; the client clock is never trusted by itself.
class GuessController extends Notifier<GuessState> {
  GuessController(this.gameId);

  final String gameId;

  /// Empty time-up notices that arrive a hair before the server's deadline are
  /// retried (1 s apart) at most this many times.
  static const int maxAutoRetries = 3;
  static const Duration _autoRetryDelay = Duration(seconds: 1);
  static const Duration _networkRetryDelay = Duration(seconds: 2);

  late final GameApi _api = ref.read(gameApiProvider);
  late final DateTime Function() _clock = ref.read(clockProvider);

  Duration _offset = Duration.zero;
  void Function()? _stopTicker;
  RoundStart? _pendingNext;
  int _autoRetries = 0;
  DateTime? _nextAutoAt;
  bool _autoGaveUp = false;
  int _loadToken = 0;

  /// Rounds that already have a server answer: never sent again.
  final Set<String> _answeredRounds = {};

  @override
  GuessState build() {
    ref.onDispose(_stopTick);
    scheduleMicrotask(load);
    return const GuessState();
  }

  DateTime get _serverNow => _clock().add(_offset);

  // ---- loading ------------------------------------------------------------

  /// Opens the game where it stands (A11.1 `resume_game`): the open round
  /// (timer continues), the result of the closed last round (also after a
  /// page reload), the Game Over view, or a new round. Also the retry action.
  Future<void> load() async {
    final token = ++_loadToken;
    _stopTick();
    state = state.copyWith(
      phase: GuessPhase.loading,
      error: null,
      actionError: null,
      advancing: false,
    );
    try {
      await ref.read(sessionProvider.future);
      final meta = state.meta ?? await _api.getGameMeta(gameId);
      final resume = await _api.resumeGame(gameId);
      if (token != _loadToken) return;
      state = state.copyWith(meta: meta);
      switch (resume) {
        case ResumeOpen(:final start):
          _apply(start);
        case ResumeResult():
          _applyResult(resume);
        case ResumeCompleted(:final game):
          _showFinished(game);
        case ResumeAbandoned():
          // Unchanged pre-A11.1 behaviour: handled like `game_finished`.
          throw const GameFinished();
        case ResumeNoRound():
          final start = await _api.startRound(gameId);
          if (token != _loadToken) return;
          _apply(start);
      }
    } on Object catch (e) {
      if (token != _loadToken) return;
      final error = GameError.fromException(e);
      if (error is GameFinished && await _showFinishedFromMeta()) return;
      if (token != _loadToken) return;
      state = state.copyWith(phase: GuessPhase.failed, error: error);
    }
  }

  /// `start_round` said the game is over (e.g. a reload after the last round):
  /// shows the finished view with the total from the own `games` row (read
  /// fresh). false = the total could not be read, the caller shows the error.
  Future<bool> _showFinishedFromMeta() async {
    try {
      final meta = await _api.getGameMeta(gameId);
      final total = meta.totalScore;
      if (total == null) return false;
      state = state.copyWith(
        meta: meta,
        phase: GuessPhase.finished,
        round: null,
        result: null,
        remaining: null,
        error: null,
        actionError: null,
        game: GameSummary(
          gameId: gameId,
          status: 'completed',
          totalScore: total,
          roundsPlayed: state.game?.roundCount ?? 5,
          roundCount: state.game?.roundCount ?? 5,
        ),
      );
      return true;
    } on Object {
      return false;
    }
  }

  void _apply(RoundStart start) {
    final round = start.round;
    if (round == null) {
      _stopTick();
      state = state.copyWith(
        phase: GuessPhase.finished,
        advancing: false,
        round: null,
        game: start.game,
        result: null,
        remaining: null,
        actionError: null,
      );
      return;
    }
    // The server's clock for THIS response (every start_round, not just once).
    _offset = round.serverNow.difference(_clock());
    final sameRound = state.round?.roundId == round.roundId;
    final hints = [...round.hints]
      ..sort((a, b) => a.position.compareTo(b.position));
    _autoRetries = 0;
    _nextAutoAt = null;
    _autoGaveUp = false;
    state = state.copyWith(
      phase: GuessPhase.playing,
      round: round,
      game: start.game,
      year: sameRound ? state.year : GuessState.defaultYear,
      pin: sameRound ? state.pin : null,
      hints: hints,
      remaining: _remaining(round),
      result: null,
      actionError: null,
      revealingHint: false,
      advancing: false,
      resultRestored: false,
    );
    _stopTick();
    if (round.deadlineAt != null) {
      _stopTicker = ref.read(tickSchedulerProvider)(_onTick);
    }
  }

  /// A11.1: the last round is already closed on the server (page reload after
  /// the guess, or an expired round the server just closed): the result view
  /// again, with no timer and no further submission for that round.
  void _applyResult(ResumeResult resume) {
    final round = resume.round;
    final result = resume.result;
    _offset = round.serverNow.difference(_clock());
    _answeredRounds.add(round.roundId);
    _pendingNext = null;
    _autoRetries = 0;
    _nextAutoAt = null;
    _autoGaveUp = false;
    _stopTick();
    state = state.copyWith(
      phase: GuessPhase.result,
      round: round,
      game: result.game,
      result: result,
      year: result.guess?.year ?? GuessState.defaultYear,
      pin: result.guess?.point,
      hints: [...round.hints]..sort((a, b) => a.position.compareTo(b.position)),
      remaining: round.deadlineAt != null ? Duration.zero : null,
      actionError: null,
      revealingHint: false,
      advancing: false,
      resultRestored: true,
    );
  }

  // ---- countdown ----------------------------------------------------------

  Duration? _remaining(RoundView round) {
    final deadline = round.deadlineAt;
    if (deadline == null) return null;
    final left = deadline.difference(_serverNow);
    return left.isNegative ? Duration.zero : left;
  }

  void _stopTick() {
    _stopTicker?.call();
    _stopTicker = null;
  }

  void _onTick() {
    final round = state.round;
    if (round == null || state.phase != GuessPhase.playing) return;
    final left = _remaining(round);
    // Rebuild only when the displayed second changes.
    if (_wholeSeconds(left) != _wholeSeconds(state.remaining)) {
      state = state.copyWith(remaining: left);
    }
    if (left == Duration.zero && !_autoGaveUp) {
      final at = _nextAutoAt;
      if (at == null || !_clock().isBefore(at)) unawaited(submit(auto: true));
    }
  }

  static int? _wholeSeconds(Duration? d) =>
      d == null ? null : (d.inMilliseconds + 999) ~/ 1000;

  // ---- player input -------------------------------------------------------

  void setYear(int year) {
    if (state.phase != GuessPhase.playing) return;
    state = state.copyWith(year: year, actionError: null);
  }

  void setPin(GeoPoint point) {
    if (state.phase != GuessPhase.playing) return;
    state = state.copyWith(pin: point, actionError: null);
  }

  void clearActionError() => state = state.copyWith(actionError: null);

  // ---- hints --------------------------------------------------------------

  Future<void> revealHint() async {
    final round = state.round;
    if (round == null || !state.canRevealHint) return;
    state = state.copyWith(revealingHint: true, actionError: null);
    try {
      final reveal = await _api.revealHint(round.roundId);
      if (state.round?.roundId != round.roundId) return;
      state = state.copyWith(
        hints: [...state.hints, reveal.hint],
        revealingHint: false,
      );
    } on Object catch (e) {
      if (state.round?.roundId != round.roundId) return;
      state = state.copyWith(
        revealingHint: false,
        actionError: GameError.fromException(e),
      );
    }
  }

  // ---- submitting ---------------------------------------------------------

  /// Sends the guess. [auto] = the countdown reached zero: with a pin the
  /// current year + pin go out, without one an empty "time is up" notice.
  Future<void> submit({bool auto = false}) async {
    final round = state.round;
    // Only one submission at a time: `submitting` is set before any await.
    if (round == null ||
        state.phase != GuessPhase.playing ||
        _answeredRounds.contains(round.roundId)) {
      return;
    }
    final pin = state.pin;
    if (!auto && pin == null) return;
    final sendGuess = pin != null;

    state = state.copyWith(phase: GuessPhase.submitting, actionError: null);
    try {
      final result = await _api.submitGuess(
        round.roundId,
        year: sendGuess ? state.year : null,
        point: sendGuess ? pin : null,
      );
      if (state.round?.roundId != round.roundId) return;
      _answeredRounds.add(round.roundId);
      _stopTick();
      state = state.copyWith(
        phase: GuessPhase.result,
        result: result,
        game: result.game,
        remaining: state.isTimed ? Duration.zero : null,
        actionError: null,
        resultRestored: false,
      );
    } on Object catch (raw) {
      if (state.round?.roundId != round.roundId) return;
      final e = GameError.fromException(raw);
      await _onSubmitError(e, auto: auto, sentGuess: sendGuess);
    }
  }

  Future<void> _onSubmitError(
    GameError e, {
    required bool auto,
    required bool sentGuess,
  }) async {
    switch (e) {
      // The server already closed the round (time ran out, or another tab):
      // not an error for the player; treat it as a 0-point timed-out round.
      case RoundAlreadyGuessed() || RoundClosed() || GameFinished():
        await _resolveClosedRound();
      // The empty time-up notice reached the server a moment before its
      // deadline: try again shortly, a few times.
      case GuessIncomplete() when auto && !sentGuess:
        _autoRetries++;
        if (_autoRetries >= maxAutoRetries) _autoGaveUp = true;
        _nextAutoAt = _clock().add(_autoRetryDelay);
        _backToPlaying(_autoGaveUp ? e : null);
      case NetworkError() when auto:
        _nextAutoAt = _clock().add(_networkRetryDelay);
        _backToPlaying(e);
      default:
        if (auto) _autoGaveUp = true;
        _backToPlaying(e);
    }
  }

  void _backToPlaying(GameError? error) {
    state = state.copyWith(phase: GuessPhase.playing, actionError: error);
  }

  /// Reads the round state again after the server closed the round on its own.
  /// `start_round` closes an expired round with 0 points and returns the next
  /// one (or the end of the game); that answer is kept for "Next round".
  Future<void> _resolveClosedRound() async {
    final current = state.round;
    try {
      final next = await _api.startRound(gameId);
      if (next.round != null && next.round!.roundId == current?.roundId) {
        _apply(next); // still open after all: keep playing
        return;
      }
      _stopTick();
      _pendingNext = next;
      state = state.copyWith(
        phase: GuessPhase.result,
        result: null,
        game: next.game,
        remaining: state.isTimed ? Duration.zero : null,
        actionError: null,
      );
    } on Object catch (raw) {
      final e = GameError.fromException(raw);
      if (e is GameFinished) {
        // The closed round was the last one: the game is already over.
        if (current != null) _answeredRounds.add(current.roundId);
        _stopTick();
        _pendingNext = RoundStart(game: _completed(state.game), round: null);
        state = state.copyWith(
          phase: GuessPhase.result,
          result: null,
          game: _completed(state.game),
          remaining: state.isTimed ? Duration.zero : null,
          actionError: null,
        );
        return;
      }
      _autoGaveUp = true;
      _backToPlaying(e);
    }
  }

  static GameSummary _completed(GameSummary? g) => GameSummary(
    gameId: g?.gameId ?? '',
    status: 'completed',
    totalScore: g?.totalScore ?? 0,
    roundsPlayed: g?.roundCount ?? 0,
    roundCount: g?.roundCount ?? 0,
  );

  // ---- moving on ----------------------------------------------------------

  /// "Next round" / "Finish game". While `start_round` is in flight the
  /// phase stays [GuessPhase.result] with [GuessState.advancing] (A12.3: the
  /// film slides meanwhile); a second press does nothing.
  Future<void> nextRound() async {
    if (state.phase != GuessPhase.result || state.advancing) return;
    final pending = _pendingNext;
    if (pending != null) {
      _pendingNext = null;
      _apply(pending);
      return;
    }
    // submit_guess already completed the game on the last round; start_round
    // would answer `game_finished`, so no call is made.
    if (state.game?.status == 'completed') {
      _showFinished(state.game);
      return;
    }
    final token = ++_loadToken;
    state = state.copyWith(advancing: true, actionError: null);
    try {
      final start = await _api.startRound(gameId);
      if (!ref.mounted || token != _loadToken) return;
      _apply(start);
    } on Object catch (raw) {
      if (!ref.mounted || token != _loadToken) return;
      final e = GameError.fromException(raw);
      if (e is GameFinished) {
        // Not an error for the player: the game is over.
        _showFinished(_completed(state.game));
        return;
      }
      // Keep the result on screen; the button can be pressed again.
      state = state.copyWith(
        phase: GuessPhase.result,
        advancing: false,
        actionError: e,
      );
    }
  }

  void _showFinished(GameSummary? game) {
    _stopTick();
    state = state.copyWith(
      advancing: false,
      phase: GuessPhase.finished,
      round: null,
      game: game,
      result: null,
      remaining: null,
      actionError: null,
    );
  }
}
