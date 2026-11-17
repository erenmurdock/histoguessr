import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/models/summary_models.dart';
import '../../core/config/app_config.dart';
import '../../core/providers.dart';
import 'share_actions.dart';

/// The finished game as `get_game_summary` returns it. Re-read by
/// `ref.invalidate` ("Try again"); dropped when the screen goes away.
final gameSummaryProvider = FutureProvider.autoDispose
    .family<FinishedGame, String>(
      (ref, gameId) => ref.watch(gameApiProvider).getGameSummary(gameId),
      // Riverpod 3 retries failed providers by itself; here the player decides
      // ("Try again") and a `game_not_finished` must show up at once.
      retry: (retryCount, error) => null,
    );

/// Clipboard / new tab / PNG download; tests inject a recording fake.
final shareActionsProvider = Provider<ShareActions>(
  (ref) => const PlatformShareActions(),
);

/// Site name on the score card and in the share text (`APP_PUBLIC_URL`).
final siteNameProvider = Provider<String>((ref) => AppConfig.siteName);
