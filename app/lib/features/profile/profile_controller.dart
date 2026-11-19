import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/game_error.dart';
import '../../core/api/models/profile_models.dart';
import '../../core/profile/display_name.dart';
import '../../core/providers.dart';
import '../game_over/game_over_providers.dart';
import '../guess/guess_providers.dart';

enum ProfilePhase { loading, ready, failed }

class ProfileState {
  const ProfileState({
    this.phase = ProfilePhase.loading,
    this.overview,
    this.loadError,
    this.nameProblem,
    this.nameError,
    this.nameSaving = false,
    this.nameSaved = false,
    this.exporting = false,
    this.exportDone = false,
    this.exportFailed = false,
    this.exportError,
    this.deleting = false,
    this.deleteError,
  });

  final ProfilePhase phase;
  final ProfileOverview? overview;
  final GameError? loadError;

  /// Early (client side) display-name feedback.
  final DisplayNameProblem? nameProblem;

  /// Server answer to the name update.
  final GameError? nameError;
  final bool nameSaving;
  final bool nameSaved;

  final bool exporting;
  final bool exportDone;
  final bool exportFailed;
  final GameError? exportError;

  final bool deleting;
  final GameError? deleteError;

  ProfileState copyWith({
    ProfilePhase? phase,
    ProfileOverview? overview,
    GameError? loadError,
    bool clearLoadError = false,
    DisplayNameProblem? nameProblem,
    GameError? nameError,
    bool clearName = false,
    bool? nameSaving,
    bool? nameSaved,
    bool? exporting,
    bool? exportDone,
    bool? exportFailed,
    GameError? exportError,
    bool clearExport = false,
    bool? deleting,
    GameError? deleteError,
    bool clearDeleteError = false,
  }) => ProfileState(
    phase: phase ?? this.phase,
    overview: overview ?? this.overview,
    loadError: clearLoadError ? null : (loadError ?? this.loadError),
    // An explicit value wins over [clearName].
    nameProblem: nameProblem ?? (clearName ? null : this.nameProblem),
    nameError: nameError ?? (clearName ? null : this.nameError),
    nameSaving: nameSaving ?? this.nameSaving,
    nameSaved: nameSaved ?? this.nameSaved,
    exporting: exporting ?? this.exporting,
    exportDone: clearExport ? false : (exportDone ?? this.exportDone),
    exportFailed: clearExport ? false : (exportFailed ?? this.exportFailed),
    exportError: clearExport ? null : (exportError ?? this.exportError),
    deleting: deleting ?? this.deleting,
    deleteError: clearDeleteError ? null : (deleteError ?? this.deleteError),
  );
}

final profileControllerProvider =
    NotifierProvider.autoDispose<ProfileController, ProfileState>(
      ProfileController.new,
    );

/// Profile page logic (A7.3). Personal data (name, e-mail, the exported JSON)
/// is never logged or printed.
class ProfileController extends Notifier<ProfileState> {
  @override
  ProfileState build() => const ProfileState();

  Future<void> load() async {
    state = state.copyWith(phase: ProfilePhase.loading, clearLoadError: true);
    try {
      final overview = await ref.read(gameApiProvider).getProfileOverview();
      state = state.copyWith(phase: ProfilePhase.ready, overview: overview);
    } on Object catch (e) {
      state = state.copyWith(
        phase: ProfilePhase.failed,
        loadError: GameError.fromException(e),
      );
    }
  }

  /// Validates, then saves the display name.
  Future<void> saveName(String raw) async {
    if (state.nameSaving) return;
    final check = validateDisplayName(raw);
    if (!check.isValid) {
      state = state.copyWith(
        clearName: true,
        nameProblem: check.problem,
        nameSaved: false,
      );
      return;
    }
    state = state.copyWith(clearName: true, nameSaving: true, nameSaved: false);
    try {
      await ref.read(gameApiProvider).updateDisplayName(check.name!);
      final old = state.overview;
      state = state.copyWith(
        nameSaving: false,
        nameSaved: true,
        overview: old == null
            ? null
            : ProfileOverview(
                displayName: check.name,
                memberSince: old.memberSince,
                gamesPlayed: old.gamesPlayed,
                averageScore: old.averageScore,
                bestScore: old.bestScore,
                dailyStreak: old.dailyStreak,
                eras: old.eras,
                recent: old.recent,
              ),
      );
    } on Object catch (e) {
      state = state.copyWith(
        nameSaving: false,
        nameError: GameError.fromException(e),
      );
    }
  }

  /// Forgets the "saved" / error line once the user edits the field again.
  void nameEdited() {
    if (state.nameSaved ||
        state.nameProblem != null ||
        state.nameError != null) {
      state = state.copyWith(clearName: true, nameSaved: false);
    }
  }

  /// Remembers the language on the profile (best effort).
  Future<void> rememberLanguage(String languageCode) async {
    try {
      await ref.read(gameApiProvider).updateProfileLocale(languageCode);
    } on Object {
      // The browser keeps the choice either way.
    }
  }

  /// Downloads everything stored about the account as a JSON file.
  Future<void> exportData() async {
    if (state.exporting) return;
    state = state.copyWith(exporting: true, clearExport: true);
    try {
      final data = await ref.read(gameApiProvider).exportMyData();
      final text = const JsonEncoder.withIndent('  ').convert(data);
      final now = ref.read(clockProvider)();
      final day =
          '${now.year.toString().padLeft(4, '0')}-'
          '${now.month.toString().padLeft(2, '0')}-'
          '${now.day.toString().padLeft(2, '0')}';
      final ok = await ref
          .read(shareActionsProvider)
          .saveFile(
            utf8.encode(text),
            'histoguessr-verilerim-$day.json',
            'application/json',
          );
      state = state.copyWith(
        exporting: false,
        exportDone: ok,
        exportFailed: !ok,
      );
    } on Object catch (e) {
      state = state.copyWith(
        exporting: false,
        exportError: GameError.fromException(e),
      );
    }
  }

  /// Deletes the account. True when it is gone (the caller leaves the page);
  /// the error stays in [ProfileState.deleteError] otherwise.
  Future<bool> deleteAccount() async {
    if (state.deleting) return false;
    state = state.copyWith(deleting: true, clearDeleteError: true);
    try {
      await ref.read(gameApiProvider).deleteMyAccount();
    } on Object catch (e) {
      state = state.copyWith(
        deleting: false,
        deleteError: GameError.fromException(e),
      );
      return false;
    }
    // The server session is gone with the account: sign out locally and start
    // a fresh guest session; failures here do not matter.
    try {
      await ref.read(authServiceProvider).signOutToGuest();
    } on Object {
      // The guest session is created lazily by the next page.
    }
    ref.invalidate(sessionProvider);
    ref.read(accountNoticeProvider.notifier).set(AccountNotice.deleted);
    return true;
  }
}
