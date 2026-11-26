import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import 'sentry_scrubber.dart';
import 'telemetry_config.dart';

/// Runs [appRunner]; with Sentry configured (A10.2a) inside `SentryFlutter.init`
/// so uncaught and Flutter framework errors are reported, otherwise exactly as
/// before (Sentry never starts without a DSN).
Future<void> runWithTelemetry(
  FutureOr<void> Function() appRunner, {
  TelemetryConfig? config,
}) async {
  final cfg =
      config ?? TelemetryConfig.fromEnvironment(isRelease: kReleaseMode);
  if (!cfg.enabled) {
    await appRunner();
    return;
  }
  await SentryFlutter.init(
    (options) => applyTelemetryOptions(options, cfg),
    appRunner: appRunner,
  );
}

/// Privacy settings (separate and public for the tests).
void applyTelemetryOptions(SentryFlutterOptions options, TelemetryConfig cfg) {
  options
    ..dsn = cfg.dsn
    ..environment = cfg.environment
    ..release = cfg.release
    ..sendDefaultPii = false
    ..tracesSampleRate = null
    ..sendClientReports = false
    ..captureFailedRequests = false
    ..maxRequestBodySize = MaxRequestBodySize.never
    ..maxBreadcrumbs = 30
    ..attachStacktrace = true
    ..attachScreenshot = false
    ..attachViewHierarchy = false
    ..enableAutoPerformanceTracing = false
    ..enableUserInteractionBreadcrumbs = false
    ..enableUserInteractionTracing = false
    ..enableAutoNativeBreadcrumbs = false
    ..reportPackages = false
    ..beforeSend = beforeSendFor(debugBuild: kDebugMode)
    ..beforeBreadcrumb = scrubBreadcrumb;
  // Session replay and the feedback form stay at their defaults: off (no
  // sample rates are set, no widget is shown).
}
