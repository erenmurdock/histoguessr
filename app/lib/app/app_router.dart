import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../core/widgets/game_skeleton.dart';
import '../l10n/app_localizations.dart';
import '../core/auth/return_path.dart';
import '../core/room/room_code.dart';
import '../features/admin/admin_gate.dart';
import '../features/admin/admin_images_screen.dart';
import '../features/admin/admin_mfa_screen.dart';
import '../features/admin/bulk_import/admin_bulk_import_screen.dart';
import '../features/admin/image_form/admin_image_form_screen.dart';
import '../features/admin/image_form/image_form_state.dart';
import '../features/daily/daily_screen.dart';
import '../features/guess/guess_screen.dart';
import '../features/login/auth_callback_screen.dart';
import '../features/login/login_screen.dart';
import '../features/play_setup/play_setup_screen.dart';
import '../features/profile/profile_screen.dart';
import '../features/profile_setup/nickname_setup_guard.dart';
import '../features/profile_setup/profile_setup_screen.dart';
import '../features/room/room_entry_screen.dart';
import '../features/room/room_screen.dart';
import 'session_gate.dart';
import 'supabase_gate.dart';

/// Route paths. `/` is the dev gallery / DEV_PAGE selector for now.
abstract final class AppRoutes {
  static const String home = '/';

  /// Free Play setup (A6.1).
  static const String play = '/oyna';

  /// Daily Challenge page (A6.2).
  static const String daily = '/gunluk';

  /// Login page (`?donus=` = return path) and its redirect target (A7.1a).
  static const String login = '/giris';
  static const String loginCallback = '/giris/donus';

  /// Profile page (A7.3, permanent accounts only).
  static const String profile = '/profil';

  /// One-time nickname + avatar step (A11.0a; `?donus=` = return path).
  /// Never a return path itself.
  static const String profileSetup = '/profil/kimlik';

  /// Admin panel (A8.1b): the image pool, and its MFA (TOTP) step.
  static const String admin = '/admin';
  static const String adminMfa = '/admin/mfa';

  /// Admin image form (A8.3c): a new image, or one by id.
  static const String adminImageNew = '/admin/gorsel/yeni';
  static const String adminBulk = '/admin/gorsel/toplu';
  static String adminImage(String id) => '/admin/gorsel/$id';
  static String game(String gameId) => '/oyun/$gameId';

  /// Friends' room (A13.5): set one up or type a code; the room itself.
  /// Linked from nowhere until A13.12.
  static const String rooms = '/oda';
  static String room(String code) => '/oda/$code';

  /// The game with the phone's map full screen (A12.4b).
  static String gameMap(String gameId) => '/oyun/$gameId?harita=1';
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
  // Every page waits for Supabase AND a session (anonymous when there is
  // none) before it builds, so no data request goes out without one. The
  // redirect page is the exception: it first exchanges the URL's code.
  Widget guarded(
    Widget child, {
    bool needsSession = true,
    WidgetBuilder? loading,
  }) {
    final page = needsSession
        ? SessionGate(loading: loading, child: child)
        : child;
    return gate != null
        ? gate(page)
        : SupabaseGate(loading: loading, child: page);
  }

  return GoRouter(
    initialLocation: initialLocation,
    redirect: redirectHomeToPlay
        ? (context, state) =>
              state.uri.path == AppRoutes.home ? AppRoutes.play : null
        : null,
    routes: [
      GoRoute(path: AppRoutes.home, builder: (context, state) => home(context)),
      // A11.0a: these three send a permanent account without a chosen
      // nickname to the one-time setup step first.
      GoRoute(
        path: AppRoutes.daily,
        builder: (context, state) => guarded(
          const NicknameSetupGuard(
            location: AppRoutes.daily,
            child: DailyScreen(),
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.play,
        builder: (context, state) => guarded(
          const NicknameSetupGuard(
            location: AppRoutes.play,
            child: PlaySetupScreen(),
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.profile,
        builder: (context, state) => guarded(
          const NicknameSetupGuard(
            location: AppRoutes.profile,
            child: ProfileScreen(),
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.profileSetup,
        builder: (context, state) => guarded(
          ProfileSetupScreen(returnTo: state.uri.queryParameters['donus']),
        ),
      ),
      GoRoute(
        path: AppRoutes.admin,
        builder: (context, state) =>
            guarded(const AdminGate(child: AdminImagesScreen())),
      ),
      GoRoute(
        path: AppRoutes.adminImageNew,
        builder: (context, state) =>
            guarded(const AdminGate(child: AdminImageFormScreen())),
      ),
      GoRoute(
        path: AppRoutes.adminBulk,
        builder: (context, state) =>
            guarded(const AdminGate(child: AdminBulkImportScreen())),
      ),
      GoRoute(
        path: '/admin/gorsel/:id',
        builder: (context, state) => guarded(
          AdminGate(
            child: AdminImageFormScreen(
              key: ValueKey(state.pathParameters['id']),
              imageId: state.pathParameters['id'],
              carried: state.extra is ImageFormValues
                  ? state.extra as ImageFormValues
                  : null,
            ),
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.adminMfa,
        builder: (context, state) => guarded(const AdminMfaScreen()),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => guarded(
          LoginScreen(
            returnTo: state.uri.queryParameters['donus'],
            reauth: isReauthQuery(state.uri.query),
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.loginCallback,
        builder: (context, state) =>
            guarded(const AuthCallbackScreen(), needsSession: false),
      ),
      GoRoute(
        path: AppRoutes.rooms,
        builder: (context, state) => guarded(
          const NicknameSetupGuard(
            location: AppRoutes.rooms,
            child: RoomEntryScreen(),
          ),
        ),
      ),
      GoRoute(
        path: '/oda/:code',
        // "abc-234" becomes "ABC234", so one room has one address.
        redirect: (context, state) {
          final typed = state.pathParameters['code']!;
          final code = parseRoomCode(typed);
          return code == null || code == typed ? null : AppRoutes.room(code);
        },
        builder: (context, state) {
          final code = state.pathParameters['code']!;
          return guarded(
            NicknameSetupGuard(
              location: AppRoutes.room(code),
              child: RoomScreen(key: ValueKey('room-$code'), code: code),
            ),
          );
        },
      ),
      GoRoute(
        path: '/oyun/:gameId',
        builder: (context, state) => guarded(
          GuessScreen(
            key: ValueKey(state.pathParameters['gameId']),
            gameId: state.pathParameters['gameId']!,
            mapInUrl: state.uri.queryParameters['harita'] == '1',
          ),
          loading: (context) =>
              GameSkeleton(label: AppLocalizations.of(context).guessLoading),
        ),
      ),
    ],
  );
}
