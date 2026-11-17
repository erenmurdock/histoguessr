import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../features/guess/guess_screen.dart';
import 'supabase_gate.dart';

/// Route paths. `/` is the dev gallery / DEV_PAGE selector for now.
abstract final class AppRoutes {
  static const String home = '/';
  static String game(String gameId) => '/oyun/$gameId';
}

/// Builds the app router. [home] is the page at `/` (DEV_PAGE switch);
/// [gate] wraps pages that need Supabase (replaceable in tests).
GoRouter buildRouter({
  required Widget Function(BuildContext context) home,
  Widget Function(Widget child)? gate,
  String initialLocation = AppRoutes.home,
}) {
  Widget guarded(Widget child) =>
      gate != null ? gate(child) : SupabaseGate(child: child);
  return GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(path: AppRoutes.home, builder: (context, state) => home(context)),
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
