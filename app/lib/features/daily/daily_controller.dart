import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/game_error.dart';
import '../../core/api/models/game_models.dart';
import '../../core/providers.dart';
import '../guess/guess_providers.dart';
import 'daily_format.dart';

enum DailyPhase { loading, notStarted, inProgress, completed, failed }

class DailyViewState {
  const DailyViewState({
    this.phase = DailyPhase.loading,
    this.status,
    this.error,
    this.remainingSeconds = 0,
    this.busy = false,
    this.actionError,
  });

  final DailyPhase phase;
  final DailyStatus? status;

  /// Why the status could not be loaded ([DailyPhase.failed]).
  final GameError? error;

  /// Seconds to the next daily (server clock), see [DailyController].
  final int remainingSeconds;

  /// "Start" / "Continue" / "See the answers" is running.
  final bool busy;
  final GameError? actionError;

  DailyViewState copyWith({
    DailyPhase? phase,
    DailyStatus? status,
    GameError? error,
    bool clearError = false,
    int? remainingSeconds,
    bool? busy,
    GameError? actionError,
    bool clearActionError = false,
  }) => DailyViewState(
    phase: phase ?? this.phase,
    status: status ?? this.status,
    error: clearError ? null : (error ?? this.error),
    remainingSeconds: remainingSeconds ?? this.remainingSeconds,
    busy: busy ?? this.busy,
    actionError: clearActionError ? null : (actionError ?? this.actionError),
  );
}

DailyPhase phaseOf(DailyState s) => switch (s) {
  DailyState.notStarted => DailyPhase.notStarted,
  DailyState.inProgress => DailyPhase.inProgress,
  DailyState.completed => DailyPhase.completed,
};

final dailyControllerProvider =
    NotifierProvider.autoDispose<DailyController, DailyViewState>(
      DailyController.new,
    );

/// Daily screen state: today's status (`get_daily_status`), the countdown to
/// the next daily and the one action that needs a game id (`start_daily_game`
/// returns the player's game of the day, finished or not).
class DailyController extends Notifier<DailyViewState> {
  /// server_now − client clock, taken at every status load. The countdown is
  /// `next_daily_starts_at − (clock() + offset)`.
  Duration _offset = Duration.zero;
  void Function()? _stopTicker;
  DateTime? _lastRollover;
  int _loadSeq = 0;

  @override
  DailyViewState build() {
    ref.onDispose(() => _stopTicker?.call());
    Future.microtask(_load);
    return const DailyViewState();
  }

  DateTime get _serverNow => ref.read(clockProvider)().add(_offset);

  /// Loads the status again ("Try again", day rollover).
  void reload() {
    state = state.copyWith(
      phase: DailyPhase.loading,
      clearError: true,
      clearActionError: true,
    );
    Future.microtask(_load);
  }

  Future<void> _load() async {
    final seq = ++_loadSeq;
    _stopTicker?.call();
    _stopTicker = null;
    try {
      final status = await ref.read(gameApiProvider).getDailyStatus();
      if (!ref.mounted || seq != _loadSeq) return;
      _offset = status.serverNow.difference(ref.read(clockProvider)());
      state = DailyViewState(
        phase: phaseOf(status.state),
        status: status,
        remainingSeconds: secondsUntil(status.nextDailyStartsAt, _serverNow),
      );
      _stopTicker = ref.read(tickSchedulerProvider)(_onTick);
    } on Object catch (e) {
      if (!ref.mounted || seq != _loadSeq) return;
      state = DailyViewState(
        phase: DailyPhase.failed,
        error: GameError.fromException(e),
      );
    }
  }

  void _onTick() {
    final status = state.status;
    if (!ref.mounted || status == null || state.phase == DailyPhase.loading) {
      return;
    }
    final now = _serverNow;
    final secs = secondsUntil(status.nextDailyStartsAt, now);
    if (secs != state.remainingSeconds) {
      state = state.copyWith(remainingSeconds: secs);
    }
    if (secs == 0) {
      // A new day has begun: read the status again. If the server has not
      // rolled over yet (clock skew), try again at most every 5 seconds.
      final last = _lastRollover;
      if (last == null || now.difference(last) >= const Duration(seconds: 5)) {
        _lastRollover = now;
        reload();
      }
    }
  }

  /// Asks for the game id of today's game (creating it when there is none) and
  /// returns it; null on error ([DailyViewState.actionError]) or while busy.
  /// Stays busy on success: the screen navigates away right after.
  Future<String?> openGame() async {
    if (state.busy || state.status == null) return null;
    state = state.copyWith(busy: true, clearActionError: true);
    try {
      final game = await ref.read(gameApiProvider).startDailyGame();
      return game.gameId;
    } on Object catch (e) {
      if (ref.mounted) {
        state = state.copyWith(
          busy: false,
          actionError: GameError.fromException(e),
        );
      }
      return null;
    }
  }
}
