/// Error-tracking (Sentry) configuration (A10.2a).
///
/// Everything comes from `--dart-define` and is optional: without
/// `SENTRY_DSN` Sentry never starts and the app behaves as before. The DSN is
/// never written into code or git.
class TelemetryConfig {
  const TelemetryConfig({
    required this.enabled,
    this.dsn,
    required this.environment,
    this.release,
  });

  /// Sentry is off (no DSN, or one that is not a DSN).
  const TelemetryConfig.disabled()
    : enabled = false,
      dsn = null,
      environment = 'dev',
      release = null;

  static const String dsnEnvName = 'SENTRY_DSN';
  static const String environmentEnvName = 'SENTRY_ENVIRONMENT';
  static const String releaseEnvName = 'APP_RELEASE';

  final bool enabled;
  final String? dsn;
  final String environment;

  /// Null lets the SDK derive it from the package version.
  final String? release;

  /// From the build's dart-defines.
  static TelemetryConfig fromEnvironment({required bool isRelease}) => resolve(
    dsn: const String.fromEnvironment(dsnEnvName),
    environment: const String.fromEnvironment(environmentEnvName),
    release: const String.fromEnvironment(releaseEnvName),
    isRelease: isRelease,
  );

  /// Pure resolution (unit tested). An empty or malformed DSN switches
  /// Sentry off quietly: error tracking must never stop the app.
  static TelemetryConfig resolve({
    required String dsn,
    String environment = '',
    String release = '',
    required bool isRelease,
  }) {
    final trimmed = dsn.trim();
    if (!_looksLikeDsn(trimmed)) return const TelemetryConfig.disabled();
    final env = environment.trim();
    final rel = release.trim();
    return TelemetryConfig(
      enabled: true,
      dsn: trimmed,
      environment: env.isNotEmpty ? env : (isRelease ? 'prod' : 'dev'),
      release: rel.isNotEmpty ? rel : null,
    );
  }

  /// `https://<public key>@<host>/<project id>`.
  static bool _looksLikeDsn(String value) {
    if (value.isEmpty) return false;
    final uri = Uri.tryParse(value);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.userInfo.isNotEmpty &&
        !uri.userInfo.contains(':') &&
        uri.host.isNotEmpty &&
        uri.pathSegments.isNotEmpty &&
        uri.pathSegments.last.isNotEmpty;
  }
}
