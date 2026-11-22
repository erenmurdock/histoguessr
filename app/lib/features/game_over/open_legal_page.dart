import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/legal/legal_page.dart';
import 'game_over_providers.dart';

/// Opens a static legal page in a NEW tab through [ShareActions.openUrl]
/// (`launchUrl` with `_blank` on the web). The current tab keeps its state
/// (sign-in form, game); the router is never involved. A refused pop-up is
/// ignored: the page is only informational.
Future<void> openLegalPage(WidgetRef ref, LegalPage page) async {
  try {
    await ref.read(shareActionsProvider).openUrl(page.uri());
  } on Object {
    // Nothing to recover: the player can still use the app.
  }
}
