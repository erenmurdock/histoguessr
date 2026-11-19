import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'auth_gateway.dart';
import 'mfa_models.dart';

/// What went wrong during TOTP enrolment / verification, without any raw
/// message or secret (A8.1b). The UI maps each kind to a localized text.
enum MfaErrorKind { invalidCode, rateLimited, expired, network, unknown }

class MfaError implements Exception {
  const MfaError(this.kind);

  final MfaErrorKind kind;

  /// Maps any thrown object; never keeps the original message.
  factory MfaError.from(Object error) {
    if (error is MfaError) return error;
    if (error is sb.AuthException) {
      final fields = {error.code, error.statusCode};
      bool any(Set<String> codes) => fields.any(codes.contains);
      if (any({'mfa_verification_failed', 'mfa_verification_rejected'})) {
        return const MfaError(MfaErrorKind.invalidCode);
      }
      if (any({'mfa_challenge_expired'})) {
        return const MfaError(MfaErrorKind.expired);
      }
      if (any({
        'over_request_rate_limit',
        'over_email_send_rate_limit',
        'over_sms_send_rate_limit',
        '429',
      })) {
        return const MfaError(MfaErrorKind.rateLimited);
      }
      if (error is sb.AuthRetryableFetchException) {
        return const MfaError(MfaErrorKind.network);
      }
      return const MfaError(MfaErrorKind.unknown);
    }
    if (error is TimeoutException) return const MfaError(MfaErrorKind.network);
    final type = error.runtimeType.toString();
    if (type.contains('SocketException') || type.contains('ClientException')) {
      return const MfaError(MfaErrorKind.network);
    }
    return const MfaError(MfaErrorKind.unknown);
  }

  @override
  String toString() => 'MfaError(${kind.name})';
}

/// TOTP rules on top of [AuthGateway] primitives (A8.1b). Every failure is an
/// [MfaError].
class MfaService {
  MfaService(this._gateway);

  final AuthGateway _gateway;

  static final RegExp _code = RegExp(r'^\d{6}$');

  /// True for a well-formed 6-digit code (checked before any network call).
  static bool isValidCode(String code) => _code.hasMatch(code);

  /// Starts a new enrolment. A factor that was started but never verified
  /// (page reload, abandoned screen) is removed first: the server refuses a
  /// second factor with the same name and its old secret is useless.
  Future<MfaEnrollment> startEnrollment() async {
    try {
      final factors = await _gateway.listFactors();
      for (final f in factors) {
        if (f.isTotp && !f.isVerified) await _gateway.unenrollFactor(f.id);
      }
      return await _gateway.enrollTotp();
    } on Object catch (e) {
      throw MfaError.from(e);
    }
  }

  /// The id of the user's verified TOTP factor, or null when there is none.
  Future<String?> verifiedFactorId() async {
    try {
      final factors = await _gateway.listFactors();
      for (final MfaFactorInfo f in factors) {
        if (f.isTotp && f.isVerified) return f.id;
      }
      return null;
    } on Object catch (e) {
      throw MfaError.from(e);
    }
  }

  /// Verifies [code] against [factorId] (challenge + verify; the session
  /// becomes aal2). A malformed code never reaches the network.
  Future<void> verify(String factorId, String code) async {
    if (!isValidCode(code)) throw const MfaError(MfaErrorKind.invalidCode);
    try {
      await _gateway.verifyTotp(factorId, code);
    } on Object catch (e) {
      throw MfaError.from(e);
    }
  }
}
