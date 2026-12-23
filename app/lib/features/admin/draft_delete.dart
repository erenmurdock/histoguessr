import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/models/admin_models.dart';
import '../../core/providers.dart';
import '../../l10n/admin_l10n.dart';
import '../../l10n/app_localizations.dart';
import 'admin_providers.dart';

/// Deletes draft images for good (A8.5) and starts the R2 cleanup.
///
/// The server judges every image on its own, so the result can list skipped
/// images; only a call-level problem (not an admin, a network error, bad ids)
/// throws. Afterwards the pool list and the counters are reloaded, and the
/// cleanup Edge Function is asked, without waiting, to remove the files of
/// the deleted images (its failure only delays the cleanup: the keys stay
/// queued in the database).
///
/// Takes the [ProviderContainer] (not a widget ref): the admin may leave the
/// page while the call runs, and the reload and the cleanup must still
/// happen. Callers pass `ProviderScope.containerOf(context, listen: false)`.
Future<AdminDeleteResult> deleteDraftImages(
  ProviderContainer container,
  List<String> imageIds,
) async {
  final result = await container
      .read(gameApiProvider)
      .adminDeleteDraftImages(imageIds);
  container.invalidate(adminImagesProvider);
  container.invalidate(adminPoolStatsProvider);
  if (result.cleanupPending > 0) {
    unawaited(container.read(imageCleanupApiProvider).run());
  }
  return result;
}

/// One notice for a delete result: the count of deleted drafts and, for the
/// skipped ones, the distinct reasons (no ids, no titles).
String deleteResultMessage(AppLocalizations l, AdminDeleteResult r) {
  final deleted = r.deleted.length;
  final skipped = r.skipped.length;
  final head = skipped == 0
      ? l.adminDeleteDone(deleted)
      : deleted == 0
      ? l.adminDeleteNone
      : l.adminDeletePartial(deleted, skipped);
  final reasons = {for (final s in r.skipped) l.adminImageErrorMessage(s.code)};
  return reasons.isEmpty ? head : '$head ${reasons.join(' ')}';
}
