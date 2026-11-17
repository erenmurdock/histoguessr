import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../features/daily/daily_screen.dart';
import '../features/guess/guess_screen.dart';
import '../features/play_setup/play_setup_screen.dart';
import 'supabase_gate.dart';

/// Route paths. `/` is the dev gallery / DEV_PAGE selector for now.
abstract final class AppRoutes {
  static const String home = '/';

  /// Free Play setup (A6.1).
  static const String play = '/oyna';

  /// Daily Challenge page (A6.2).
  static const String daily = '/gunluk';
  static String game(String gameId) => '/oyun/$gameId';
}

/// Builds the app router. [home] is the page at `/` (DEV_PAGE switch);
/// [gate] wraps pages that need Supabase (replaceable in tests). With
/// [redirectHomeToPlay] `/` forwards to [AppRoutes.play] (no DEV_PAGE; the
/// real home page comes in A9.2).
GoRouter buildRouter({
  required Widget Function(BuildContext context) home,
  Widget Function(Widget child)? gate,
  String initialLocation = AppRoutes.home,
  bool redirectHomeToPlay = false,
}) {
  Widget guarded(Widget child) =>
      gate != null ? gate(child) : SupabaseGate(child: child);
  return GoRouter(
    initialLocation: initialLocation,
    redirect: redirectHomeToPlay
        ? (context, state) =>
              state.uri.path == AppRoutes.home ? AppRoutes.play : null
        : null,
    routes: [
      GoRoute(path: AppRoutes.home, builder: (context, state) => home(context)),
      GoRoute(
        path: AppRoutes.daily,
        builder: (context, state) => guarded(const DailyScreen()),
      ),
      GoRoute(
        path: AppRoutes.play,
        builder: (context, state) => guarded(const PlaySetupScreen()),
      ),
      GoRoute(
        path: '/oyun/:gameId',
        builder: (context, state) => guarded(
          GuessScreen(
            key: ValueKey(state.pathParameters['gameId']),
            gameId: state.pathParameters['gameId']!,
          ),
        ),
      ),
    ],
  );
}
