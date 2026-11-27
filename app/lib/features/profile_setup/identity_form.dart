import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/game_error.dart';
import '../../core/api/models/identity_models.dart';
import '../../core/profile/avatars.dart';
import '../../core/profile/nickname.dart';
import '../../core/providers.dart';

/// Wait after the last keystroke before asking the server (A11.0a).
final nicknameCheckDebounceProvider = Provider<Duration>(
  (ref) => const Duration(milliseconds: 400),
);

/// Live state of the nickname check.
sealed class NameCheck {
  const NameCheck();
}

/// Nothing to show (unchanged own name).
class NameIdle extends NameCheck {
  const NameIdle();
}

class NameChecking extends NameCheck {
  const NameChecking();
}

class NameAvailable extends NameCheck {
  const NameAvailable();
}

/// A local format rule failed (never sent to the server).
class NameLocalProblem extends NameCheck {
  const NameLocalProblem(this.problem);
  final NicknameProblem problem;
}

/// The server refused the name (taken, reserved, invalid, limit) or the
/// check itself failed.
class NameServerProblem extends NameCheck {
  const NameServerProblem(this.error);
  final GameError error;
}

class IdentityFormState {
  const IdentityFormState({
    this.initialized = false,
    this.initialName = '',
    this.initialAvatar = defaultAvatarId,
    this.name = '',
    this.avatar = defaultAvatarId,
    this.check = const NameIdle(),
    this.changes,
    this.saving = false,
    this.saveError,
    this.saved = false,
  });

  final bool initialized;

  /// What the server has now (the setup screen's defaults).
  final String initialName;
  final int initialAvatar;

  /// The current input (raw text) and choice.
  final String name;
  final int avatar;
  final NameCheck check;
  final NicknameChangeState? changes;
  final bool saving;
  final GameError? saveError;

  /// True right after a successful save (cleared by the next edit).
  final bool saved;

  bool get nameChanged => cleanNickname(name) != cleanNickname(initialName);
  bool get avatarChanged => avatar != initialAvatar;
  bool get dirty => nameChanged || avatarChanged;

  /// The name cannot be sent as it is (known local / server refusal).
  bool get nameBlocked =>
      check is NameLocalProblem || check is NameServerProblem;

  IdentityFormState copyWith({
    bool? initialized,
    String? initialName,
    int? initialAvatar,
    String? name,
    int? avatar,
    NameCheck? check,
    NicknameChangeState? changes,
    bool? saving,
    GameError? saveError,
    bool clearSaveError = false,
    bool? saved,
  }) => IdentityFormState(
    initialized: initialized ?? this.initialized,
    initialName: initialName ?? this.initialName,
    initialAvatar: initialAvatar ?? this.initialAvatar,
    name: name ?? this.name,
    avatar: avatar ?? this.avatar,
    check: check ?? this.check,
    changes: changes ?? this.changes,
    saving: saving ?? this.saving,
    saveError: clearSaveError ? null : (saveError ?? this.saveError),
    saved: saved ?? this.saved,
  );
}

/// Nickname + avatar form shared by the setup screen and the profile page
/// (A11.0a). The server decides; the client only helps: local format rules
/// first, then a debounced `check_nickname` (stale answers ignored by a
/// request number).
class IdentityFormController extends Notifier<IdentityFormState> {
  Timer? _debounce;
  int _request = 0;

  @override
  IdentityFormState build() {
    ref.onDispose(() => _debounce?.cancel());
    return const IdentityFormState();
  }

  /// Fills the form from the server's current values (once; later calls
  /// with the same values are ignored so a rebuild never drops typing).
  void init({
    required String name,
    required int? avatarId,
    NicknameChangeState? changes,
    bool force = false,
  }) {
    if (state.initialized && !force) return;
    final avatar = isValidAvatarId(avatarId) ? avatarId! : defaultAvatarId;
    final local = nicknameProblem(name);
    state = IdentityFormState(
      initialized: true,
      initialName: name,
      initialAvatar: avatar,
      name: name,
      avatar: avatar,
      changes: changes,
      // An old name that breaks the rules is shown at once.
      check: local == null ? const NameIdle() : NameLocalProblem(local),
    );
  }

  void nameEdited(String raw) {
    _debounce?.cancel();
    final req = ++_request;
    final local = nicknameProblem(raw);
    if (local != null) {
      state = state.copyWith(
        name: raw,
        check: NameLocalProblem(local),
        clearSaveError: true,
        saved: false,
      );
      return;
    }
    if (cleanNickname(raw) == cleanNickname(state.initialName)) {
      state = state.copyWith(
        name: raw,
        check: const NameIdle(),
        clearSaveError: true,
        saved: false,
      );
      return;
    }
    state = state.copyWith(
      name: raw,
      check: const NameChecking(),
      clearSaveError: true,
      saved: false,
    );
    _debounce = Timer(ref.read(nicknameCheckDebounceProvider), () {
      _check(req, raw);
    });
  }

  Future<void> _check(int req, String raw) async {
    try {
      final r = await ref.read(gameApiProvider).checkNickname(raw);
      if (!ref.mounted || req != _request) return;
      final error = r.error;
      state = state.copyWith(
        check: r.available || error == null
            ? const NameAvailable()
            : NameServerProblem(error),
      );
    } on GameError catch (e) {
      if (!ref.mounted || req != _request) return;
      // A failed check is not a verdict: the save will ask again. Only the
      // rate limit is worth showing.
      state = state.copyWith(
        check: e is NicknameCheckLimited
            ? NameServerProblem(e)
            : const NameIdle(),
      );
    }
  }

  void avatarChosen(int id) {
    if (!isValidAvatarId(id)) return;
    state = state.copyWith(avatar: id, clearSaveError: true, saved: false);
  }

  /// Saves. [confirmName] = always send the name (setup screen: confirming
  /// the automatic name sets the "chosen" marker); otherwise only changed
  /// fields go. Returns true on success (also when nothing had to be sent).
  Future<bool> save({bool confirmName = false}) async {
    if (state.saving) return false;
    final local = nicknameProblem(state.name);
    if (local != null) {
      state = state.copyWith(check: NameLocalProblem(local));
      return false;
    }
    final sendName = confirmName || state.nameChanged;
    final sendAvatar = confirmName || state.avatarChanged;
    if (!sendName && !sendAvatar) {
      state = state.copyWith(saved: true);
      return true;
    }
    _debounce?.cancel();
    _request++;
    state = state.copyWith(saving: true, clearSaveError: true, saved: false);
    try {
      final r = await ref
          .read(gameApiProvider)
          .setProfile(
            displayName: sendName ? cleanNickname(state.name) : null,
            avatarId: sendAvatar ? state.avatar : null,
          );
      if (!ref.mounted) return true;
      state = IdentityFormState(
        initialized: true,
        initialName: r.displayName,
        initialAvatar: r.avatarId,
        name: r.displayName,
        avatar: r.avatarId,
        changes: r.changes,
        saved: true,
      );
      _lastSaved = r;
      return true;
    } on GameError catch (e) {
      if (!ref.mounted) return false;
      final nameError =
          e is NicknameTaken ||
          e is NicknameReserved ||
          e is NicknameInvalid ||
          e is NicknameRateLimited;
      state = state.copyWith(
        saving: false,
        check: nameError ? NameServerProblem(e) : null,
        saveError: nameError ? null : e,
      );
      return false;
    }
  }

  ProfileIdentity? _lastSaved;

  /// The server's answer of the last successful save (null before).
  ProfileIdentity? get lastSaved => _lastSaved;
}

final identityFormProvider =
    NotifierProvider.autoDispose<IdentityFormController, IdentityFormState>(
      IdentityFormController.new,
    );
