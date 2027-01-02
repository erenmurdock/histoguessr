import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../captcha/captcha_provider.dart';
import 'account_marker.dart';
import 'auth_error.dart';
import 'auth_gateway.dart';
import 'login_intent_storage.dart';
import 'merge_ticket_storage.dart';
import 'pending_code_storage.dart';

/// Login rules on top of [AuthGateway] primitives (A7.1a). Every failure is
/// thrown as an [AuthError] (no raw message, URL or token).
class AuthService {
  AuthService(
    this._gateway, [
    this._captcha = const DisabledCaptcha(),
    this._tickets = const MergeTicketStorage(),
    this._pendingCodes,
    this._accountMarker = const AccountMarker(),
  ]);

  final AuthGateway _gateway;
  final CaptchaProvider _captcha;
  final MergeTicketStorage _tickets;
  final PendingCodeStorage? _pendingCodes;
  final AccountMarker _accountMarker;

  /// A fresh single-use token for ONE protected call (never reused, C2).
  Future<String?> _token(String action) => _captcha.getToken(action: action);

  /// True while the current user is a guest (anonymous session).
  bool get isGuest => _gateway.isAnonymous;

  /// Intent to remember across the Google redirect: a guest is linked
  /// (same user id), anyone else signs in normally.
  LoginIntent googleIntent() =>
      _gateway.isAnonymous ? LoginIntent.link : LoginIntent.signIn;

  Future<void> continueWithGoogle(String redirectTo) async {
    try {
      if (_gateway.isAnonymous) {
        await _gateway.startGoogleLink(redirectTo);
      } else {
        await _gateway.startGoogleSignIn(redirectTo);
      }
    } on Object catch (e) {
      throw AuthError.from(e);
    }
  }

  /// Re-authentication of a signed-in permanent account (A7.3): a normal
  /// Google sign-in (never a link, no transfer ticket).
  Future<void> reauthWithGoogle(String redirectTo) async {
    try {
      if (_gateway.isAnonymous) throw const AuthError(AuthErrorKind.unknown);
      await _gateway.startGoogleSignIn(redirectTo);
    } on Object catch (e) {
      throw AuthError.from(e);
    }
  }

  /// Re-authentication by mail (A7.3): the code goes to the account's OWN
  /// address only (taken from the session, never from the caller), and never
  /// creates a user.
  Future<void> reauthEmailCode(String redirectTo) async {
    try {
      final email = _gateway.snapshot?.email;
      if (_gateway.isAnonymous || email == null || email.isEmpty) {
        throw const AuthError(AuthErrorKind.invalidEmail);
      }
      await _gateway.sendEmailOtp(
        email,
        redirectTo,
        createUser: false,
        captchaToken: await _token('email_otp'),
      );
    } on Object catch (e) {
      throw AuthError.from(e);
    }
  }

  /// After "identity already exists": sign in to that account, on purpose.
  Future<void> signInWithGoogleInstead(String redirectTo) async {
    try {
      await _gateway.startGoogleSignIn(redirectTo);
    } on Object catch (e) {
      throw AuthError.from(e);
    }
  }

  /// Mails the code. Returns the intent of the mail that was sent:
  /// [LoginIntent.link] only when the guest's account gets the address;
  /// [LoginIntent.signIn] for everything else, including a guest whose
  /// address already belongs to an account (fallback sign-in code). The UI
  /// shows the same "sent" text in all cases (S3).
  ///
  /// [beforeSignInFallback] runs (errors ignored) in the fallback case only,
  /// right before the sign-in mail is requested, while the guest session is
  /// still the active one (A7.2: this is where the transfer ticket is taken).
  Future<LoginIntent> sendEmailCode(
    String email,
    String redirectTo, {
    Future<void> Function()? beforeSignInFallback,
  }) async {
    try {
      if (_gateway.isAnonymous) {
        try {
          await _gateway.updateEmail(email, redirectTo);
          return LoginIntent.link;
        } on sb.AuthException catch (e) {
          if (!_isEmailTaken(e)) rethrow;
          if (beforeSignInFallback != null) {
            try {
              await beforeSignInFallback();
            } on Object {
              // The transfer is optional; the sign-in mail still goes out.
            }
          }
          await _gateway.sendEmailOtp(
            email,
            redirectTo,
            createUser: false,
            captchaToken: await _token('email_otp'),
          );
          return LoginIntent.signIn;
        }
      }
      await _gateway.sendEmailOtp(
        email,
        redirectTo,
        createUser: true,
        captchaToken: await _token('email_otp'),
      );
      return LoginIntent.signIn;
    } on Object catch (e) {
      throw AuthError.from(e);
    }
  }

  /// Signs in with the code from the mail (A12.6). [intent] is what
  /// [sendEmailCode] returned for that mail; it decides the kind of code the
  /// server expects.
  Future<void> verifyEmailCode(
    String email,
    String code,
    LoginIntent intent,
  ) async {
    try {
      await _gateway.verifyEmailCode(
        email,
        code,
        emailChange: intent == LoginIntent.link,
      );
    } on Object catch (e) {
      throw AuthError.fromCodeCheck(e);
    }
    await _secureConverted(intent);
  }

  /// Finishes the redirect (Google, or a mail link from before A12.6).
  Future<void> completeCallback(Uri uri, LoginIntent intent) async {
    try {
      await _gateway.exchangeFromUrl(uri);
    } on Object catch (e) {
      throw AuthError.from(e);
    }
    await _secureConverted(intent);
  }

  /// After a successful guest conversion the token is refreshed (the
  /// `is_anonymous` claim changes) and every OTHER session of the account is
  /// signed out (S13: a pre-hijack attempt keeps no session).
  Future<void> _secureConverted(LoginIntent intent) async {
    if (intent != LoginIntent.link) return;
    try {
      await _gateway.refreshSession();
    } on Object {
      // The session is valid; the claim refreshes with the next token.
    }
    try {
      await _gateway.signOut(others: true);
    } on Object {
      // Best effort; the old sessions expire with their access tokens.
    }
  }

  /// Signs out and starts a fresh guest session.
  Future<void> signOutToGuest() async {
    try {
      unawaited(_accountMarker.clear());
      unawaited(_tickets.clear());
      _pendingCodes?.clear();
      await _gateway.signOut();
      await ensureSession(_gateway, captcha: _captcha);
    } on Object catch (e) {
      throw AuthError.from(e is AuthFailure ? e.cause : e);
    }
  }

  static bool _isEmailTaken(sb.AuthException e) {
    const taken = {'email_exists', 'user_already_exists'};
    return taken.contains(e.code) || taken.contains(e.statusCode);
  }
}
