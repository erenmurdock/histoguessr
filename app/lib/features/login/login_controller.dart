import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_error.dart';
import '../../core/auth/login_intent_storage.dart';
import '../../core/providers.dart';
import '../guess/guess_providers.dart';

enum LoginPhase { form, sending, sent }

/// Seconds the send button stays locked after a request (A7.1a, S8).
const int loginCooldownSeconds = 60;

final RegExp _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$');

/// True for a plausible address (the server decides the rest).
bool isPlausibleEmail(String raw) {
  final v = raw.trim();
  return v.length <= 254 && _emailPattern.hasMatch(v);
}

class LoginState {
  const LoginState({
    this.phase = LoginPhase.form,
    this.sentTo,
    this.error,
    this.invalidEmail = false,
    this.cooldownSeconds = 0,
    this.googleBusy = false,
  });

  final LoginPhase phase;

  /// Address shown in the "sent" box (typed text, never from the server).
  final String? sentTo;
  final AuthError? error;
  final bool invalidEmail;
  final int cooldownSeconds;
  final bool googleBusy;

  LoginState copyWith({
    LoginPhase? phase,
    String? sentTo,
    AuthError? error,
    bool clearError = false,
    bool? invalidEmail,
    int? cooldownSeconds,
    bool? googleBusy,
  }) => LoginState(
    phase: phase ?? this.phase,
    sentTo: sentTo ?? this.sentTo,
    error: clearError ? null : (error ?? this.error),
    invalidEmail: invalidEmail ?? this.invalidEmail,
    cooldownSeconds: cooldownSeconds ?? this.cooldownSeconds,
    googleBusy: googleBusy ?? this.googleBusy,
  );
}

final loginControllerProvider =
    NotifierProvider.autoDispose<LoginController, LoginState>(
      LoginController.new,
    );

class LoginController extends Notifier<LoginState> {
  DateTime? _cooldownEnd;
  void Function()? _stopTicker;

  @override
  LoginState build() {
    ref.onDispose(() => _stopTicker?.call());
    return const LoginState();
  }

  /// Google: links a guest (same user id), else normal sign-in. The page
  /// navigates away on success.
  Future<void> google(String returnTo) async {
    if (state.googleBusy || state.phase == LoginPhase.sending) return;
    final service = ref.read(authServiceProvider);
    state = state.copyWith(googleBusy: true, clearError: true);
    await ref
        .read(loginIntentStorageProvider)
        .save(
          LoginIntentRecord(intent: service.googleIntent(), returnTo: returnTo),
        );
    if (!ref.mounted) return;
    try {
      await service.continueWithGoogle(ref.read(authRedirectUrlProvider));
    } on AuthError catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(googleBusy: false, error: e);
    }
  }

  /// Re-authentication (A7.3): Google sign-in again, never a link.
  Future<void> reauthGoogle(String returnTo) async {
    if (state.googleBusy || state.phase == LoginPhase.sending) return;
    state = state.copyWith(googleBusy: true, clearError: true);
    await ref
        .read(loginIntentStorageProvider)
        .save(
          LoginIntentRecord(intent: LoginIntent.signIn, returnTo: returnTo),
        );
    if (!ref.mounted) return;
    try {
      await ref
          .read(authServiceProvider)
          .reauthWithGoogle(ref.read(authRedirectUrlProvider));
    } on AuthError catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(googleBusy: false, error: e);
    }
  }

  /// Re-authentication (A7.3): the sign-in mail goes to the account's own
  /// address (read from the session by the service, not from the form).
  Future<void> reauthEmail(String returnTo) async {
    if (state.phase == LoginPhase.sending || state.cooldownSeconds > 0) return;
    state = state.copyWith(phase: LoginPhase.sending, clearError: true);
    try {
      final intents = ref.read(loginIntentStorageProvider);
      await ref
          .read(authServiceProvider)
          .reauthEmailLink(ref.read(authRedirectUrlProvider));
      // The mail is gone: remember where to return even if the page is not.
      await intents.save(
        LoginIntentRecord(intent: LoginIntent.signIn, returnTo: returnTo),
      );
      if (!ref.mounted) return;
      state = state.copyWith(
        phase: LoginPhase.sent,
        sentTo: ref.read(authGatewayProvider).snapshot?.email,
      );
      _startCooldown();
    } on AuthError catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(phase: LoginPhase.form, error: e);
      if (e.kind == AuthErrorKind.rateLimited) _startCooldown();
    }
  }

  /// Mails the link. Same "sent" result whether or not the address is known.
  Future<void> sendEmail(String raw, String returnTo) async {
    if (state.phase == LoginPhase.sending || state.cooldownSeconds > 0) return;
    final email = raw.trim();
    if (!isPlausibleEmail(email)) {
      state = state.copyWith(invalidEmail: true, clearError: true);
      return;
    }
    state = state.copyWith(
      phase: LoginPhase.sending,
      invalidEmail: false,
      clearError: true,
    );
    try {
      final intents = ref.read(loginIntentStorageProvider);
      final intent = await ref
          .read(authServiceProvider)
          .sendEmailLink(
            email,
            ref.read(authRedirectUrlProvider),
            beforeSignInFallback: ref.read(mergeServiceProvider).prepareTicket,
          );
      // The mail is gone: remember where to return even if the page is not.
      await intents.save(LoginIntentRecord(intent: intent, returnTo: returnTo));
      if (!ref.mounted) return;
      state = state.copyWith(phase: LoginPhase.sent, sentTo: email);
      _startCooldown();
    } on AuthError catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(phase: LoginPhase.form, error: e);
      if (e.kind == AuthErrorKind.rateLimited) _startCooldown();
    }
  }

  void useOtherAddress() {
    state = state.copyWith(
      phase: LoginPhase.form,
      clearError: true,
      invalidEmail: false,
    );
  }

  void _startCooldown() {
    final clock = ref.read(clockProvider);
    _cooldownEnd = clock().add(const Duration(seconds: loginCooldownSeconds));
    _stopTicker?.call();
    state = state.copyWith(cooldownSeconds: loginCooldownSeconds);
    _stopTicker = ref.read(tickSchedulerProvider)(() {
      final end = _cooldownEnd;
      if (end == null) return;
      final ms = end.difference(clock()).inMilliseconds;
      final left = ms <= 0 ? 0 : (ms / 1000).ceil();
      if (left != state.cooldownSeconds) {
        state = state.copyWith(cooldownSeconds: left);
      }
      if (left == 0) {
        _stopTicker?.call();
        _stopTicker = null;
      }
    });
  }
}
