import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/login_intent_storage.dart';
import '../../core/auth/merge_service.dart';
import '../../core/providers.dart';
import '../profile_setup/profile_setup_screen.dart';

/// The steps after every successful sign-in, shared by the redirect page and
/// the mailed code (A12.6): hands over the guest's games, tells the next page
/// about it, renews the session. Returns where to go. Never throws and needs
/// no page: it finishes even if the user has left meanwhile.
Future<String> finishSignIn(
  ProviderContainer container,
  LoginIntentRecord record,
) async {
  container.read(pendingCodeStorageProvider).clear();
  // A7.2: a ticket exists only when the user left a guest session for an
  // existing account. Never blocks sign-in.
  final outcome = await container
      .read(mergeServiceProvider)
      .claimStored(record.intent);
  if (outcome is! MergeNone) {
    container.read(mergeOutcomeProvider.notifier).set(outcome);
  }
  container.invalidate(sessionProvider);
  // A11.0a: a permanent account that has not chosen its nickname yet (new
  // account, guest just linked, or an account from before A11.0a) goes to the
  // one-time setup step first. A failed read never blocks the sign-in (the
  // page guards ask again later).
  final snap = container.read(authGatewayProvider).snapshot;
  if (snap == null || snap.isAnonymous) return record.returnTo;
  try {
    final row = await container.read(gameApiProvider).getMyProfile();
    if (row != null && row.needsSetup) {
      return profileSetupLocation(record.returnTo);
    }
  } on Object {
    // fall through
  }
  return record.returnTo;
}
