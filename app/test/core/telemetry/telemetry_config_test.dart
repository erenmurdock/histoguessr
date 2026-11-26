import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/telemetry/telemetry_config.dart';

void main() {
  const goodDsn = 'https://abc123@o1.ingest.de.sentry.io/42';

  test('empty or malformed DSN switches Sentry off', () {
    for (final dsn in [
      '',
      '   ',
      'not a dsn',
      'http://abc@host/1',
      'https://host/1',
      'https://a:b@host/1',
      'https://abc@host',
    ]) {
      expect(
        TelemetryConfig.resolve(dsn: dsn, isRelease: true).enabled,
        isFalse,
        reason: dsn,
      );
    }
  });

  test('a valid DSN enables it with environment defaults', () {
    final prod = TelemetryConfig.resolve(dsn: goodDsn, isRelease: true);
    expect(prod.enabled, isTrue);
    expect(prod.environment, 'prod');
    expect(prod.release, isNull);
    expect(
      TelemetryConfig.resolve(dsn: goodDsn, isRelease: false).environment,
      'dev',
    );
  });

  test('explicit environment and release win', () {
    final c = TelemetryConfig.resolve(
      dsn: goodDsn,
      environment: ' staging ',
      release: 'histoguessr@1.2.3',
      isRelease: true,
    );
    expect(c.environment, 'staging');
    expect(c.release, 'histoguessr@1.2.3');
  });

  test('no dart-define in the test build -> disabled', () {
    expect(TelemetryConfig.fromEnvironment(isRelease: false).enabled, isFalse);
  });
}
