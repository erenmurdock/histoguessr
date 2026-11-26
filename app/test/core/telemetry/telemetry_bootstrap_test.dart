import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/telemetry/telemetry_bootstrap.dart';
import 'package:histoguessr/core/telemetry/telemetry_config.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

void main() {
  test('without a DSN the app runs and Sentry never starts', () async {
    var ran = false;
    await runWithTelemetry(
      () => ran = true,
      config: const TelemetryConfig.disabled(),
    );
    expect(ran, isTrue);
    expect(Sentry.isEnabled, isFalse);
  });

  test('the privacy options are applied', () {
    final options = SentryFlutterOptions();
    applyTelemetryOptions(
      options,
      TelemetryConfig.resolve(
        dsn: 'https://abc@o1.ingest.de.sentry.io/42',
        isRelease: true,
      ),
    );
    expect(options.sendDefaultPii, isFalse);
    expect(options.tracesSampleRate, isNull);
    expect(options.captureFailedRequests, isFalse);
    expect(options.sendClientReports, isFalse);
    expect(options.attachScreenshot, isFalse);
    expect(options.attachViewHierarchy, isFalse);
    expect(options.maxRequestBodySize, MaxRequestBodySize.never);
    expect(options.replay.sessionSampleRate, isNull);
    expect(options.replay.onErrorSampleRate, isNull);
    expect(options.environment, 'prod');
    expect(options.beforeSend, isNotNull);
    expect(options.beforeBreadcrumb, isNotNull);
  });
}
