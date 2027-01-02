import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/game_error.dart';
import '../../core/api/models/game_models.dart';
import '../../core/providers.dart';
import 'filter_availability.dart';
import 'play_setup_state.dart';
import 'play_setup_storage.dart';

/// Active eras and regions from the server. Re-read by `ref.invalidate`; no
/// automatic retry (the player decides).
final filterOptionsProvider = FutureProvider.autoDispose<FilterOptions>(
  (ref) => ref.watch(gameApiProvider).getFilterOptions(),
  retry: (retryCount, error) => null,
);

/// Where the last setup is remembered; tests inject a fake.
final playSetupStorageProvider = Provider<PlaySetupStorage>(
  (ref) => const SharedPrefsPlaySetupStorage(),
);

/// Wait after the last filter change before the pool is counted.
final countDebounceProvider = Provider<Duration>(
  (ref) => const Duration(milliseconds: 300),
);

/// Image pool size for the current filters.
sealed class PoolCount {
  const PoolCount();
}

class PoolCountLoading extends PoolCount {
  const PoolCountLoading();
}

class PoolCountReady extends PoolCount {
  const PoolCountReady(this.count, this.enough);
  final int count;
  final bool enough;
}

class PoolCountFailed extends PoolCount {
  const PoolCountFailed(this.error);
  final GameError error;
}

/// What the screen is busy with (blocks double taps).
enum PlayBusy { none, free }

class PlaySetupState {
  const PlaySetupState({
    this.setup = PlaySetup.defaults,
    this.options,
    this.availability = FilterAvailability.all,
    this.loadError,
    this.count = const PoolCountLoading(),
    this.busy = PlayBusy.none,
    this.actionError,
  });

  final PlaySetup setup;

  /// Null while eras/regions and the remembered setup are loading.
  /// Only the eras that are offered.
  final FilterOptions? options;

  /// What is left out because it has too few photos.
  final FilterAvailability availability;
  final GameError? loadError;
  final PoolCount count;
  final PlayBusy busy;

  /// Error of the last start / daily attempt.
  final GameError? actionError;

  bool get ready => options != null;

  bool get canStart {
    final c = count;
    return ready && busy == PlayBusy.none && c is PoolCountReady && c.enough;
  }

  PlaySetupState copyWith({
    PlaySetup? setup,
    FilterOptions? options,
    FilterAvailability? availability,
    GameError? loadError,
    bool clearLoadError = false,
    PoolCount? count,
    PlayBusy? busy,
    GameError? actionError,
    bool clearActionError = false,
  }) => PlaySetupState(
    setup: setup ?? this.setup,
    options: options ?? this.options,
    availability: availability ?? this.availability,
    loadError: clearLoadError ? null : (loadError ?? this.loadError),
    count: count ?? this.count,
    busy: busy ?? this.busy,
    actionError: clearActionError ? null : (actionError ?? this.actionError),
  );
}

final playSetupControllerProvider =
    NotifierProvider.autoDispose<PlaySetupController, PlaySetupState>(
      PlaySetupController.new,
    );

class PlaySetupController extends Notifier<PlaySetupState> {
  Timer? _debounce;
  int _countSeq = 0;

  @override
  PlaySetupState build() {
    ref.onDispose(() => _debounce?.cancel());
    Future.microtask(_load);
    return const PlaySetupState();
  }

  Future<void> _load() async {
    try {
      final options = await ref.read(filterOptionsProvider.future);
      if (!ref.mounted) return;
      final availability = await ref.read(
        filterAvailabilityProvider(availabilityKey(options)).future,
      );
      if (!ref.mounted) return;
      final storage = ref.read(playSetupStorageProvider);
      final saved = await storage.load();
      if (!ref.mounted) return;
      final known = (saved ?? PlaySetup.defaults).sanitized(options);
      final setup = availability.sanitize(known);
      // A choice that is no longer offered must not come back unseen.
      if (setup != known) unawaited(storage.save(setup));
      state = state.copyWith(
        options: FilterOptions(
          eraIds: availability.eras(options.eraIds),
          regionIds: options.regionIds,
        ),
        availability: availability,
        setup: setup,
        clearLoadError: true,
      );
      _recount(immediately: true);
    } on Object catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(loadError: GameError.fromException(e));
    }
  }

  /// Retry after a failed load of eras/regions.
  void reload() {
    ref.invalidate(filterOptionsProvider);
    state = state.copyWith(clearLoadError: true);
    Future.microtask(_load);
  }

  // ---- choices -------------------------------------------------------------

  void toggleEra(String id) {
    final options = state.options;
    if (options == null) return;
    _apply(state.setup.toggleEra(id, options.eraIds));
  }

  void selectAllEras() => _apply(state.setup.clearEras());

  void selectRegion(String? id) => _apply(state.setup.copyWith(regionId: id));

  void selectKind(PlayKind kind) => _apply(state.setup.copyWith(kind: kind));

  void selectTime(PlayTime time) => _apply(state.setup.copyWith(time: time));

  void _apply(PlaySetup next) {
    if (!state.ready || next == state.setup) return;
    final poolChanged =
        next.toFilters().eraIds?.join(',') !=
            state.setup.toFilters().eraIds?.join(',') ||
        next.regionId != state.setup.regionId ||
        next.kind != state.setup.kind;
    state = state.copyWith(setup: next, clearActionError: true);
    unawaited(ref.read(playSetupStorageProvider).save(next));
    if (poolChanged) _recount();
  }

  // ---- pool count ----------------------------------------------------------

  /// Counts the pool for the current filters: debounced, and only the newest
  /// request may write its answer.
  void _recount({bool immediately = false}) {
    _debounce?.cancel();
    final seq = ++_countSeq;
    state = state.copyWith(count: const PoolCountLoading());
    final wait = immediately ? Duration.zero : ref.read(countDebounceProvider);
    _debounce = Timer(wait, () => unawaited(_count(seq)));
  }

  Future<void> _count(int seq) async {
    final filters = state.setup.toFilters();
    PoolCount result;
    try {
      final c = await ref.read(gameApiProvider).countFreeGameImages(filters);
      result = PoolCountReady(c.count, c.enough);
    } on Object catch (e) {
      result = PoolCountFailed(GameError.fromException(e));
    }
    if (!ref.mounted || seq != _countSeq) return;
    state = state.copyWith(count: result);
  }

  // ---- starting ------------------------------------------------------------

  /// Creates the game; returns its id, or null (see [PlaySetupState.actionError]).
  Future<String?> start() async {
    if (!state.canStart) return null;
    state = state.copyWith(busy: PlayBusy.free, clearActionError: true);
    final setup = state.setup;
    try {
      final created = await ref
          .read(gameApiProvider)
          .createFreeGame(
            setup.toFilters(),
            roundTimeLimitSeconds: setup.time.seconds,
          );
      // Stays busy: the screen navigates away right after, so a second tap
      // cannot open a second game.
      return created.gameId;
    } on Object catch (e) {
      if (ref.mounted) {
        state = state.copyWith(
          busy: PlayBusy.none,
          actionError: GameError.fromException(e),
        );
      }
      return null;
    }
  }
}
