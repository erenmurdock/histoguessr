import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_error.dart';
import '../../core/auth/login_intent_storage.dart';
import '../../core/auth/pending_code_storage.dart';
import '../../core/providers.dart';
import '../guess/guess_providers.dart';
import 'sign_in_completion.dart';

enum LoginPhase { form, sending, sent }

/// Seconds the send button stays locked after a request (A7.1a, S8).
const int loginCooldownSeconds = 60;

/// Digits of the mailed code. The server does not tell its length: Supabase's
/// "Email OTP length" must have the same value (docs/ops/a12_6_giris_kodu.md).
const int loginCodeLength = 6;

/// Seconds "Giriş yap" stays locked after "too many attempts".
const int loginCodeLockSeconds = 30;

final RegExp _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$');

/// True for a plausible address (the server decides the rest).
bool isPlausibleEmail(String raw) {
  final v = raw.trim();
  return v.length <= 254 && _emailPattern.hasMatch(v);
}

class LoginState {
  const LoginState({
    this.phase = LoginPhase.form,
    this.pending,
    this.error,
    this.invalidEmail = false,
    this.cooldownSeconds = 0,
    this.googleBusy = false,
    this.resending = false,
    this.verifying = false,
    this.codeIncomplete = false,
    this.codeLockSeconds = 0,
  });

  final LoginPhase phase;

  /// The last mailed code (address as typed, never from the server); the code
  /// itself is only ever in the text field.
  final PendingCode? pending;
  final AuthError? error;
  final bool invalidEmail;
  final int cooldownSeconds;
  final bool googleBusy;

  /// A new code is being mailed from the code screen.
  final bool resending;

  /// The code is being checked or, once accepted, the sign-in is finishing.
  final bool verifying;
  final bool codeIncomplete;
  final int codeLockSeconds;

  LoginState copyWith({
    LoginPhase? phase,
    PendingCode? pending,
    AuthError? error,
    bool clearError = false,
    bool? invalidEmail,
    int? cooldownSeconds,
    bool? googleBusy,
    bool? resending,
    bool? verifying,
    bool? codeIncomplete,
    int? codeLockSeconds,
  }) => LoginState(
    phase: phase ?? this.phase,
    pending: pending ?? this.pending,
    error: clearError ? null : (error ?? this.error),
    invalidEmail: invalidEmail ?? this.invalidEmail,
    cooldownSeconds: cooldownSeconds ?? this.cooldownSeconds,
    googleBusy: googleBusy ?? this.googleBusy,
    resending: resending ?? this.resending,
    verifying: verifying ?? this.verifying,
    codeIncomplete: codeIncomplete ?? this.codeIncomplete,
    codeLockSeconds: codeLockSeconds ?? this.codeLockSeconds,
  );
}

final loginControllerProvider =
    NotifierProvider.autoDispose<LoginController, LoginState>(
      LoginController.new,
    );

class LoginController extends Notifier<LoginState> {
  DateTime? _cooldownEnd;
  DateTime? _codeLockEnd;
  void Function()? _stopTicker;

  @override
  LoginState build() {
    ref.onDispose(() => _stopTicker?.call());
    final pending = _restore();
    if (pending == null) return const LoginState();
    _cooldownEnd = pending.sentAt.add(
      const Duration(seconds: loginCooldownSeconds),
    );
    final left = _left(_cooldownEnd);
    if (left > 0) _startTicker();
    return LoginState(
      phase: LoginPhase.sent,
      pending: pending,
      cooldownSeconds: left,
    );
  }

  /// The code screen from before a reload, if it still fits who is signed in.
  PendingCode? _restore() {
    final storage = ref.read(pendingCodeStorageProvider);
    final pending = storage.read(ref.read(clockProvider)());
    if (pending == null) return null;
    final snap = ref.read(authGatewayProvider).snapshot;
    final guest = snap?.isAnonymous ?? false;
    final fits = pending.reauth
        ? snap != null && !guest && snap.email == pending.email
        : pending.intent == LoginIntent.link
        ? guest
        : snap == null || guest;
    if (fits) return pending;
    storage.clear();
    return null;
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

  /// Re-authentication (A7.3): the code goes to the account's own address
  /// (read from the session by the service, not from the form).
  Future<void> reauthEmail(String returnTo) async {
    final email = ref.read(authGatewayProvider).snapshot?.email ?? '';
    await _send(email, returnTo, reauth: true);
  }

  /// Mails the code. Same "sent" result whether or not the address is known.
  Future<void> sendEmail(String raw, String returnTo) async {
    final email = raw.trim();
    if (!_canSend) return;
    if (!isPlausibleEmail(email)) {
      state = state.copyWith(invalidEmail: true, clearError: true);
      return;
    }
    await _send(email, returnTo, reauth: false);
  }

  /// "Tekrar gönder" on the code screen, which stays open meanwhile. The new
  /// mail makes the old code invalid.
  Future<void> resend() async {
    final last = state.pending;
    if (last == null || state.phase != LoginPhase.sent) return;
    await _send(last.email, last.returnTo, reauth: last.reauth);
  }

  bool get _canSend =>
      state.phase != LoginPhase.sending &&
      !state.resending &&
      !state.verifying &&
      state.cooldownSeconds == 0;

  Future<void> _send(
    String email,
    String returnTo, {
    required bool reauth,
  }) async {
    if (!_canSend) return;
    final before = state.phase;
    final again = before == LoginPhase.sent;
    state = state.copyWith(
      phase: again ? LoginPhase.sent : LoginPhase.sending,
      resending: again,
      invalidEmail: false,
      codeIncomplete: false,
      clearError: true,
    );
    final service = ref.read(authServiceProvider);
    final redirect = ref.read(authRedirectUrlProvider);
    final intents = ref.read(loginIntentStorageProvider);
    final codes = ref.read(pendingCodeStorageProvider);
    final clock = ref.read(clockProvider);
    final tickets = ref.read(mergeServiceProvider);
    try {
      var intent = LoginIntent.signIn;
      if (reauth) {
        await service.reauthEmailCode(redirect);
      } else {
        intent = await service.sendEmailCode(
          email,
          redirect,
          beforeSignInFallback: tickets.prepareTicket,
        );
      }
      // The mail is gone: remember it even if the page is not there any more.
      final pending = PendingCode(
        email: email,
        intent: intent,
        returnTo: returnTo,
        reauth: reauth,
        sentAt: clock(),
      );
      codes.save(pending);
      await intents.save(LoginIntentRecord(intent: intent, returnTo: returnTo));
      if (!ref.mounted) return;
      state = state.copyWith(
        phase: LoginPhase.sent,
        pending: pending,
        resending: false,
      );
      _startCooldown();
    } on AuthError catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(phase: before, resending: false, error: e);
      if (e.kind == AuthErrorKind.rateLimited) _startCooldown();
    }
  }

  /// Checks the typed code and finishes the sign-in. Returns the page to open,
  /// or null when it did not work ([LoginState] says why). Everything after
  /// the first await goes through the container, so an accepted code is
  /// finished even if the page is gone.
  Future<String?> verifyCode(String code) async {
    final pending = state.pending;
    if (pending == null ||
        state.phase != LoginPhase.sent ||
        state.verifying ||
        state.resending ||
        state.codeLockSeconds > 0) {
      return null;
    }
    if (code.length != loginCodeLength) {
      state = state.copyWith(codeIncomplete: true, clearError: true);
      return null;
    }
    state = state.copyWith(
      verifying: true,
      codeIncomplete: false,
      clearError: true,
    );
    final container = ref.container;
    try {
      await container
          .read(authServiceProvider)
          .verifyEmailCode(pending.email, code, pending.intent);
    } on AuthError catch (e) {
      if (!ref.mounted) return null;
      state = state.copyWith(verifying: false, error: e);
      if (e.kind == AuthErrorKind.rateLimited) _startCodeLock();
      return null;
    }
    // The record kept for the redirect page is not needed any more.
    await container.read(loginIntentStorageProvider).take();
    return finishSignIn(
      container,
      LoginIntentRecord(intent: pending.intent, returnTo: pending.returnTo),
    );
  }

  /// The user edits the code: the old message no longer applies.
  void codeEdited() {
    if (state.error == null && !state.codeIncomplete) return;
    state = state.copyWith(clearError: true, codeIncomplete: false);
  }

  /// Back to the form ("Farklı bir adres kullan", "Geri dön").
  void useOtherAddress() {
    if (state.verifying || state.resending) return;
    ref.read(pendingCodeStorageProvider).clear();
    state = state.copyWith(
      phase: LoginPhase.form,
      clearError: true,
      invalidEmail: false,
      codeIncomplete: false,
    );
  }

  int _left(DateTime? end) {
    if (end == null) return 0;
    final ms = end.difference(ref.read(clockProvider)()).inMilliseconds;
    return ms <= 0 ? 0 : (ms / 1000).ceil();
  }

  void _startCooldown() {
    _cooldownEnd = ref
        .read(clockProvider)()
        .add(const Duration(seconds: loginCooldownSeconds));
    state = state.copyWith(cooldownSeconds: loginCooldownSeconds);
    _startTicker();
  }

  void _startCodeLock() {
    _codeLockEnd = ref
        .read(clockProvider)()
        .add(const Duration(seconds: loginCodeLockSeconds));
    state = state.copyWith(codeLockSeconds: loginCodeLockSeconds);
    _startTicker();
  }

  void _startTicker() {
    _stopTicker?.call();
    _stopTicker = ref.read(tickSchedulerProvider)(() {
      final send = _left(_cooldownEnd);
      final code = _left(_codeLockEnd);
      if (send != state.cooldownSeconds || code != state.codeLockSeconds) {
        state = state.copyWith(cooldownSeconds: send, codeLockSeconds: code);
      }
      if (send == 0 && code == 0) {
        _stopTicker?.call();
        _stopTicker = null;
      }
    });
  }
}
