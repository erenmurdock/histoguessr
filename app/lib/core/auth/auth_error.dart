import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../captcha/captcha_provider.dart';
import 'auth_gateway.dart' show AuthFailure;

/// What went wrong during login, without any raw message, URL or token
/// (A7.1a, S2/S11). The UI maps each kind to a localized text.
enum AuthErrorKind {
  rateLimited,
  invalidEmail,
  identityConflict,
  expiredLink,
  wrongBrowser,

  /// The mailed code was refused (A12.6), whatever the reason.
  invalidCode,
  cancelled,
  providerUnavailable,
  network,

  /// The security check (CAPTCHA) could not be completed (A7.1b).
  captcha,
  unknown,
}

class AuthError implements Exception {
  const AuthError(this.kind);

  final AuthErrorKind kind;

  /// For a refused e-mail code (A12.6): every 4xx answer except the rate limit
  /// looks the same, so the text never tells anything about the account (S3).
  /// Server trouble (5xx) is a general failure, not a wrong code and not the
  /// user's connection.
  factory AuthError.fromCodeCheck(Object error) {
    final mapped = AuthError.from(error);
    if (mapped.kind == AuthErrorKind.rateLimited ||
        error is! sb.AuthException) {
      return mapped;
    }
    final status = int.tryParse(error.statusCode ?? '') ?? 0;
    if (status >= 500) return const AuthError(AuthErrorKind.unknown);
    if (status >= 400) return const AuthError(AuthErrorKind.invalidCode);
    return mapped;
  }

  /// Maps any thrown object. Supabase puts the server code in `code`, but for
  /// errors that came back in the redirect URL `getSessionFromUrl` swaps the
  /// fields (`code` = `error`, `statusCode` = `error_code`), so both are
  /// checked. Never keeps the original message.
  factory AuthError.from(Object error) {
    if (error is AuthError) return error;
    if (error is CaptchaException) {
      return const AuthError(AuthErrorKind.captcha);
    }
    if (error is AuthFailure) return AuthError.from(error.cause);
    if (error is sb.AuthException) {
      final fields = {error.code, error.statusCode};
      bool any(Set<String> codes) => fields.any(codes.contains);
      if (any({'identity_already_exists'})) {
        return const AuthError(AuthErrorKind.identityConflict);
      }
      if (any({
        'over_email_send_rate_limit',
        'over_request_rate_limit',
        'over_sms_send_rate_limit',
        '429',
      })) {
        return const AuthError(AuthErrorKind.rateLimited);
      }
      if (any({'captcha_failed'})) {
        return const AuthError(AuthErrorKind.captcha);
      }
      if (any({'access_denied'})) {
        return const AuthError(AuthErrorKind.cancelled);
      }
      if (any({'flow_state_not_found', 'bad_code_verifier'}) ||
          error is sb.AuthPKCEGrantCodeExchangeError) {
        return const AuthError(AuthErrorKind.wrongBrowser);
      }
      if (any({'otp_expired', 'flow_state_expired'})) {
        return const AuthError(AuthErrorKind.expiredLink);
      }
      if (any({'validation_failed', 'email_address_invalid'})) {
        return const AuthError(AuthErrorKind.invalidEmail);
      }
      if (any({
        'manual_linking_disabled',
        'provider_disabled',
        'signup_disabled',
        'email_provider_disabled',
        'anonymous_provider_disabled',
      })) {
        return const AuthError(AuthErrorKind.providerUnavailable);
      }
      if (error is sb.AuthRetryableFetchException) {
        return const AuthError(AuthErrorKind.network);
      }
      return const AuthError(AuthErrorKind.unknown);
    }
    if (error is TimeoutException) {
      return const AuthError(AuthErrorKind.network);
    }
    // dart:io / package:http exceptions cannot be imported on every platform.
    final type = error.runtimeType.toString();
    if (type.contains('SocketException') || type.contains('ClientException')) {
      return const AuthError(AuthErrorKind.network);
    }
    return const AuthError(AuthErrorKind.unknown);
  }

  @override
  String toString() => 'AuthError(${kind.name})';
}
