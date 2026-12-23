import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/game_error.dart';
import '../../core/api/models/identity_models.dart';
import '../../core/api/models/profile_models.dart';
import '../../core/providers.dart';
import '../game_over/game_over_providers.dart';
import '../guess/guess_providers.dart';

enum ProfilePhase { loading, ready, failed }

class ProfileState {
  const ProfileState({
    this.phase = ProfilePhase.loading,
    this.overview,
    this.loadError,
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
      if (!ref.mounted) return;
      state = state.copyWith(phase: ProfilePhase.ready, overview: overview);
    } on Object catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        phase: ProfilePhase.failed,
        loadError: GameError.fromException(e),
      );
    }
  }

  /// A11.0a: the nickname / avatar form saved; the page shows the new
  /// values without reloading the numbers.
  void identitySaved(ProfileIdentity? saved) {
    final old = state.overview;
    if (saved == null || old == null) return;
    state = state.copyWith(overview: old.withIdentity(saved));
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
      if (!ref.mounted) return;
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
      if (!ref.mounted) return;
      state = state.copyWith(
        exporting: false,
        exportDone: ok,
        exportFailed: !ok,
      );
    } on Object catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        exporting: false,
        exportError: GameError.fromException(e),
      );
    }
  }

  /// Deletes the account. True when it is gone (the caller leaves the page);
  /// the error stays in [ProfileState.deleteError] otherwise.
  ///
  /// Once the server call is sent, the local sign-out, the new guest session
  /// and the notice must happen even if the page (and with it this
  /// auto-disposed controller) is gone meanwhile: they go through the
  /// container taken before the first await, never through [ref].
  Future<bool> deleteAccount() async {
    if (state.deleting) return false;
    final container = ref.container;
    state = state.copyWith(deleting: true, clearDeleteError: true);
    try {
      await container.read(gameApiProvider).deleteMyAccount();
    } on Object catch (e) {
      if (ref.mounted) {
        state = state.copyWith(
          deleting: false,
          deleteError: GameError.fromException(e),
        );
      }
      return false;
    }
    // The server session is gone with the account: sign out locally and start
    // a fresh guest session; failures here do not matter.
    try {
      await container.read(authServiceProvider).signOutToGuest();
    } on Object {
      // The guest session is created lazily by the next page.
    }
    container.invalidate(sessionProvider);
    container.read(accountNoticeProvider.notifier).set(AccountNotice.deleted);
    return true;
  }
}
