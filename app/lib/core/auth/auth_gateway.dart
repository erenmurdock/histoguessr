import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../captcha/captcha_provider.dart';
import 'mfa_models.dart';

/// Identity flow behind an abstraction (fakes in tests). Only primitives live
/// here; the login rules (guest linking, e-mail fallback, "sign out the other
/// sessions") are in `AuthService` so they can be tested with a fake.
abstract class AuthGateway {
  String? get currentUserId;
  bool get isAnonymous;

  /// Signed-in user for the UI, or null without a session.
  AuthSnapshot? get snapshot;

  /// Emits on every sign-in, sign-out and user update.
  Stream<AuthSnapshot?> get snapshotChanges;

  /// Creates an anonymous session ([captchaToken]: single-use Turnstile token).
  Future<void> signInAnonymously({String? captchaToken});

  /// Adds Google to the current (guest) user; the page navigates away.
  Future<void> startGoogleLink(String redirectTo);

  /// Signs in with Google (new or existing account); the page navigates away.
  Future<void> startGoogleSignIn(String redirectTo);

  /// Adds an e-mail address to the current (guest) user; Supabase mails a
  /// code. Throws `email_exists` when the address is taken.
  Future<void> updateEmail(String email, String redirectTo);

  /// Mails a one-time sign-in code.
  Future<void> sendEmailOtp(
    String email,
    String redirectTo, {
    required bool createUser,
    String? captchaToken,
  });

  /// Checks the code from the mail and signs in with it (A12.6).
  /// [emailChange]: the mail was sent by [updateEmail], else by
  /// [sendEmailOtp]. Needs neither the PKCE verifier nor a CAPTCHA token.
  Future<void> verifyEmailCode(
    String email,
    String code, {
    required bool emailChange,
  });

  /// Exchanges the redirect URL (PKCE `code`) for a session.
  Future<void> exchangeFromUrl(Uri uri);

  Future<void> refreshSession();

  /// Local sign-out, or (with [others]) every session except this one.
  Future<void> signOut({bool others = false});

  /// Starts a TOTP enrolment (A8.1b): an unverified factor with its secret.
  Future<MfaEnrollment> enrollTotp();

  /// Challenges the factor and verifies [code]; the session becomes aal2.
  Future<void> verifyTotp(String factorId, String code);

  /// The user's factors (refreshes the session first).
  Future<List<MfaFactorInfo>> listFactors();

  Future<void> unenrollFactor(String factorId);
}

/// What the UI needs to know about the signed-in user.
class AuthSnapshot {
  const AuthSnapshot({
    required this.userId,
    required this.isAnonymous,
    this.email,
    this.name,
  });

  final String userId;
  final bool isAnonymous;
  final String? email;

  /// Name from the provider's profile (Google), if any.
  final String? name;

  /// One upper-case letter for the avatar: name, else e-mail, else "?".
  String get initial {
    for (final source in [name, email]) {
      final t = source?.trim() ?? '';
      if (t.isNotEmpty) return _upperTr(String.fromCharCodes(t.runes.take(1)));
    }
    return '?';
  }
}

/// Upper case with the Turkish dotted/dotless i (Dart's default maps i to I).
String _upperTr(String ch) => switch (ch) {
  'i' => 'İ',
  'ı' => 'I',
  _ => ch.toUpperCase(),
};

/// Who is signed in; only a short id prefix is meant for display.
class SessionInfo {
  const SessionInfo({required this.userId, required this.isAnonymous});

  final String userId;
  final bool isAnonymous;

  /// First 8 characters of the user id (safe to show in dev tools).
  String get shortId => userId.length <= 8 ? userId : userId.substring(0, 8);
}

class AuthFailure implements Exception {
  const AuthFailure(this.cause);

  final Object cause;

  @override
  String toString() => 'AuthFailure: $cause';
}

/// Signs in anonymously only when there is no session yet. A fresh CAPTCHA
/// token is fetched right before the call (never when a session exists); if
/// no token can be had, the sign-in is NOT attempted (A7.1b, C2, C3, C6).
Future<SessionInfo> ensureSession(
  AuthGateway gateway, {
  CaptchaProvider captcha = const DisabledCaptcha(),
}) async {
  if (gateway.currentUserId == null) {
    try {
      final token = await captcha.getToken(action: 'anonymous_signin');
      await gateway.signInAnonymously(captchaToken: token);
    } on Object catch (e) {
      throw AuthFailure(e);
    }
  }
  final id = gateway.currentUserId;
  if (id == null) throw const AuthFailure('no session after sign-in');
  return SessionInfo(userId: id, isAnonymous: gateway.isAnonymous);
}

/// Auth options for `Supabase.initialize` (A7.1a, S6): PKCE, and no automatic
/// URL handling: the `/giris/donus` screen exchanges the redirect itself, once.
sb.FlutterAuthClientOptions buildAuthOptions() =>
    const sb.FlutterAuthClientOptions(
      authFlowType: sb.AuthFlowType.pkce,
      detectSessionInUri: false,
    );

/// The display name comes from `user_metadata` (`full_name`, then `name`), and
/// failing that from a linked identity's data (right after linking Google the
/// metadata may not carry it yet).
@visibleForTesting
AuthSnapshot? authSnapshotFromUser(sb.User? user) {
  if (user == null) return null;
  String? nameIn(Map<String, dynamic>? data) {
    final v = data?['full_name'] ?? data?['name'];
    return v is String && v.trim().isNotEmpty ? v : null;
  }

  var name = nameIn(user.userMetadata);
  for (final identity in user.identities ?? const <sb.UserIdentity>[]) {
    name ??= nameIn(identity.identityData);
  }
  return AuthSnapshot(
    userId: user.id,
    isAnonymous: user.isAnonymous,
    email: user.email,
    name: name,
  );
}

Stream<T> _mergeStreams<T>(Stream<T> a, Stream<T> b) {
  late StreamController<T> out;
  final subs = <StreamSubscription<T>>[];
  out = StreamController<T>.broadcast(
    onListen: () {
      subs
        ..add(a.listen(out.add, onError: out.addError))
        ..add(b.listen(out.add, onError: out.addError));
    },
    onCancel: () async {
      for (final s in subs) {
        await s.cancel();
      }
      subs.clear();
    },
  );
  return out.stream;
}

/// supabase_flutter implementation (default session persistence).
class SupabaseAuthGateway implements AuthGateway {
  SupabaseAuthGateway(this._auth);

  final sb.GoTrueClient _auth;

  final StreamController<AuthSnapshot?> _local =
      StreamController<AuthSnapshot?>.broadcast();

  static AuthSnapshot? _snapshotOf(sb.User? user) => authSnapshotFromUser(user);

  @override
  String? get currentUserId => _auth.currentUser?.id;

  @override
  bool get isAnonymous => _auth.currentUser?.isAnonymous ?? false;

  @override
  AuthSnapshot? get snapshot => _snapshotOf(_auth.currentUser);

  @override
  Stream<AuthSnapshot?> get snapshotChanges => _mergeStreams(
    _auth.onAuthStateChange.map((state) => _snapshotOf(state.session?.user)),
    _local.stream,
  );

  @override
  Future<void> signInAnonymously({String? captchaToken}) async {
    await _auth.signInAnonymously(captchaToken: captchaToken);
  }

  @override
  Future<void> startGoogleLink(String redirectTo) async {
    await _auth.linkIdentity(sb.OAuthProvider.google, redirectTo: redirectTo);
  }

  @override
  Future<void> startGoogleSignIn(String redirectTo) async {
    await _auth.signInWithOAuth(
      sb.OAuthProvider.google,
      redirectTo: redirectTo,
    );
  }

  @override
  Future<void> updateEmail(String email, String redirectTo) async {
    await _auth.updateUser(
      sb.UserAttributes(email: email),
      emailRedirectTo: redirectTo,
    );
  }

  @override
  Future<void> sendEmailOtp(
    String email,
    String redirectTo, {
    required bool createUser,
    String? captchaToken,
  }) async {
    await _auth.signInWithOtp(
      email: email,
      emailRedirectTo: redirectTo,
      shouldCreateUser: createUser,
      captchaToken: captchaToken,
    );
  }

  @override
  Future<void> verifyEmailCode(
    String email,
    String code, {
    required bool emailChange,
  }) async {
    final r = await _auth.verifyOTP(
      email: email,
      token: code,
      type: emailChange ? sb.OtpType.emailChange : sb.OtpType.email,
    );
    if (r.session == null) throw const AuthFailure('no session after code');
  }

  @override
  Future<void> exchangeFromUrl(Uri uri) async {
    await _auth.getSessionFromUrl(uri);
  }

  @override
  Future<void> refreshSession() async {
    await _auth.refreshSession();
    // The refreshed user carries the final profile (name, e-mail): tell the UI.
    _local.add(_snapshotOf(_auth.currentUser));
  }

  @override
  Future<void> signOut({bool others = false}) => _auth.signOut(
    scope: others ? sb.SignOutScope.others : sb.SignOutScope.local,
  );

  @override
  Future<MfaEnrollment> enrollTotp() async {
    final r = await _auth.mfa.enroll(
      factorType: sb.FactorType.totp,
      // A12.1: new enrolments show the product name; the factor name stays
      // as it was (existing factors keep it).
      issuer: 'PastPin',
      friendlyName: 'PastPin admin',
    );
    final totp = r.totp;
    if (totp == null) throw const AuthFailure('no totp enrolment data');
    return MfaEnrollment(factorId: r.id, uri: totp.uri, secret: totp.secret);
  }

  @override
  Future<void> verifyTotp(String factorId, String code) async {
    await _auth.mfa.challengeAndVerify(factorId: factorId, code: code);
    // The session now carries aal2: tell the UI.
    _local.add(_snapshotOf(_auth.currentUser));
  }

  @override
  Future<List<MfaFactorInfo>> listFactors() async {
    final r = await _auth.mfa.listFactors();
    return [
      for (final f in r.all)
        MfaFactorInfo(
          id: f.id,
          isTotp: f.factorType == sb.FactorType.totp,
          isVerified: f.status == sb.FactorStatus.verified,
        ),
    ];
  }

  @override
  Future<void> unenrollFactor(String factorId) async {
    await _auth.mfa.unenroll(factorId);
  }
}
