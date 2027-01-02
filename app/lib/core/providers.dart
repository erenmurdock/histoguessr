import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'api/game_api.dart';
import 'api/room_api.dart';
import 'api/supabase_game_api.dart';
import 'api/supabase_room_api.dart';
import 'auth/account_marker.dart';
import 'auth/auth_gateway.dart';
import 'auth/auth_service.dart';
import 'auth/login_intent_storage.dart';
import 'auth/merge_service.dart';
import 'auth/merge_ticket_storage.dart';
import 'auth/mfa_service.dart';
import 'auth/pending_code_storage.dart';
import 'captcha/captcha_config.dart';
import 'captcha/captcha_factory.dart';
import 'captcha/captcha_provider.dart';
import 'config/supabase_config.dart';
import 'storage/image_url_builder.dart';
import 'upload/file_pick.dart';
import 'upload/image_cleanup_api.dart';
import 'upload/image_processor.dart';
import 'upload/image_upload_api.dart';
import 'upload/image_upload_service.dart';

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
  (ref) => AuthService(
    ref.watch(authGatewayProvider),
    ref.watch(captchaProvider),
    ref.watch(mergeTicketStorageProvider),
    ref.watch(pendingCodeStorageProvider),
    ref.watch(accountMarkerProvider),
  ),
);

/// Tells the static home page that an account is signed in (R1).
final accountMarkerProvider = Provider<AccountMarker>(
  (ref) => const AccountMarker(),
);

/// The mailed code the user still has to type (A12.6), kept in this tab.
final pendingCodeStorageProvider = Provider<PendingCodeStorage>(
  (ref) => PendingCodeStorage(),
);

/// TOTP enrolment / verification for the admin panel (A8.1b).
final mfaServiceProvider = Provider<MfaService>(
  (ref) => MfaService(ref.watch(authGatewayProvider)),
);

/// Guest -> account game transfer (A7.2); tests override the storage / API.
final mergeTicketStorageProvider = Provider<MergeTicketStorage>(
  (ref) => const MergeTicketStorage(),
);

final mergeServiceProvider = Provider<MergeService>(
  (ref) => MergeService(
    gateway: ref.watch(authGatewayProvider),
    api: ref.watch(gameApiProvider),
    storage: ref.watch(mergeTicketStorageProvider),
    clock: DateTime.now,
  ),
);

/// Result of the transfer after the last sign-in, shown once by the page the
/// user lands on (A7.2). Null = nothing to say.
final mergeOutcomeProvider =
    NotifierProvider<MergeOutcomeNotifier, MergeOutcome?>(
      MergeOutcomeNotifier.new,
    );

class MergeOutcomeNotifier extends Notifier<MergeOutcome?> {
  @override
  MergeOutcome? build() => null;

  void set(MergeOutcome? outcome) => state = outcome;
}

/// One-off notices shown by the next page's top bar after an account change
/// (A7.3). Null = nothing to say.
enum AccountNotice { deleted }

final accountNoticeProvider =
    NotifierProvider<AccountNoticeNotifier, AccountNotice?>(
      AccountNoticeNotifier.new,
    );

class AccountNoticeNotifier extends Notifier<AccountNotice?> {
  @override
  AccountNotice? build() => null;

  void set(AccountNotice? notice) => state = notice;
}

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

/// The 12 room RPCs (A13.4); tests override it.
final roomApiProvider = Provider<RoomApi>(
  (ref) => SupabaseRoomApi.fromClient(ref.watch(supabaseClientProvider)),
);

final imageUrlBuilderProvider = Provider<ImageUrlBuilder>(
  (ref) => ImageUrlBuilder.fromEnvironment(),
);

/// Browser re-encoding for admin uploads (A8.3b); tests use a fake.
final imageProcessorProvider = Provider<ImageProcessor>(
  (ref) => createImageProcessor(),
);

/// The `admin-upload` Edge Function (A8.3b); tests use a fake.
final imageUploadApiProvider = Provider<ImageUploadApi>(
  (ref) => SupabaseImageUploadApi.fromClient(ref.watch(supabaseClientProvider)),
);

/// The `admin-file-cleanup` Edge Function (A8.5); tests use a fake.
final imageCleanupApiProvider = Provider<ImageCleanupApi>(
  (ref) =>
      SupabaseImageCleanupApi.fromClient(ref.watch(supabaseClientProvider)),
);

final imageUploadServiceProvider = Provider<ImageUploadService>(
  (ref) => ImageUploadService(
    processor: ref.watch(imageProcessorProvider),
    api: ref.watch(imageUploadApiProvider),
  ),
);

/// Opens the browser's image chooser (A8.3c admin form); tests use a fake.
final imageFilePickerProvider = Provider<Future<PickedFile?> Function()>(
  (ref) => pickImageFile,
);

/// Opens the chooser for several images (A8.4 bulk import); tests use a fake.
final imageFilesPickerProvider =
    Provider<Future<List<PickedFileHandle>> Function()>(
      (ref) => pickImageFiles,
    );

/// Opens the chooser for one CSV file (A8.4 bulk import); tests use a fake.
final csvFilePickerProvider =
    Provider<Future<List<PickedFileHandle>> Function()>((ref) => pickCsvFile);
