import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'api/game_api.dart';
import 'api/supabase_game_api.dart';
import 'auth/auth_gateway.dart';
import 'auth/auth_service.dart';
import 'auth/login_intent_storage.dart';
import 'captcha/captcha_config.dart';
import 'captcha/captcha_factory.dart';
import 'captcha/captcha_provider.dart';
import 'config/supabase_config.dart';
import 'storage/image_url_builder.dart';

/// Validated at start-up; overridden in `main` (throws if used un-overridden).
final supabaseConfigProvider = Provider<SupabaseConfig>(
  (ref) => SupabaseConfig.fromEnvironment(),
);

/// Needs `Supabase.initialize` to have run; tests override [authGatewayProvider]
/// and [gameApiProvider] instead.
final supabaseClientProvider = Provider<sb.SupabaseClient>(
  (ref) => sb.Supabase.instance.client,
);

final authGatewayProvider = Provider<AuthGateway>(
  (ref) => SupabaseAuthGateway(ref.watch(supabaseClientProvider).auth),
);

/// Language/title/visibility shared with the Turnstile widget (A7.1b).
final captchaUiProvider = Provider<CaptchaUi>((ref) => CaptchaUi());

/// CAPTCHA tokens for protected auth calls. Off without a site key (debug);
/// a release build without a key fails at start-up (see `ensureSupabaseInitialized`).
final captchaProvider = Provider<CaptchaProvider>(
  (ref) => buildCaptchaProvider(
    CaptchaConfig.fromEnvironment(isRelease: kReleaseMode),
    ref.watch(captchaUiProvider),
  ),
);

/// Current session; signs in anonymously first when there is none.
///
/// No automatic retry (Riverpod 3 retries failed providers by default): a
/// failed anonymous sign-in (429, network) must not hammer the auth endpoint;
/// the user presses "Try again" (`SessionGate`).
final sessionProvider = FutureProvider<SessionInfo>(
  (ref) => ensureSession(
    ref.watch(authGatewayProvider),
    captcha: ref.watch(captchaProvider),
  ),
  retry: (retryCount, error) => null,
);

/// Login rules (A7.1a); tests override [authGatewayProvider].
final authServiceProvider = Provider<AuthService>(
  (ref) =>
      AuthService(ref.watch(authGatewayProvider), ref.watch(captchaProvider)),
);

/// The signed-in user for the UI (null = no session yet). Seeded with the
/// current user, then follows every auth change.
final authSnapshotProvider = StreamProvider<AuthSnapshot?>((ref) async* {
  final gateway = ref.watch(authGatewayProvider);
  yield gateway.snapshot;
  yield* gateway.snapshotChanges;
});

final loginIntentStorageProvider = Provider<LoginIntentStorage>(
  (ref) => const LoginIntentStorage(),
);

/// Where Google / the mail link return to: same origin, fixed path, no query
/// (the return page is kept in [LoginIntentStorage], not in the URL).
final authRedirectUrlProvider = Provider<String>(
  (ref) => '${Uri.base.origin}/giris/donus',
);

/// The URL the callback page was opened with (tests inject one).
final callbackUriProvider = Provider<Uri>((ref) => Uri.base);

final gameApiProvider = Provider<GameApi>(
  (ref) => SupabaseGameApi.fromClient(ref.watch(supabaseClientProvider)),
);

final imageUrlBuilderProvider = Provider<ImageUrlBuilder>(
  (ref) => ImageUrlBuilder.fromEnvironment(),
);
