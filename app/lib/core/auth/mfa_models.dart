/// What the server returns when a TOTP factor is enrolled (A8.1b). The secret
/// and the otpauth URI are credentials: kept in memory only, never logged
/// ([toString] shows no value).
class MfaEnrollment {
  const MfaEnrollment({
    required this.factorId,
    required this.uri,
    required this.secret,
  });

  final String factorId;

  /// `otpauth://totp/...` address encoded by the QR code.
  final String uri;

  /// Base32 secret for authenticator apps that cannot scan the code.
  final String secret;

  @override
  String toString() => 'MfaEnrollment(<redacted>)';
}

/// A factor of the signed-in user (no secret).
class MfaFactorInfo {
  const MfaFactorInfo({
    required this.id,
    required this.isTotp,
    required this.isVerified,
  });

  final String id;
  final bool isTotp;
  final bool isVerified;

  @override
  String toString() => 'MfaFactorInfo($isTotp, $isVerified)';
}
