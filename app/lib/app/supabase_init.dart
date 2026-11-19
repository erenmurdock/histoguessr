import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../core/auth/auth_gateway.dart';
import '../core/captcha/captcha_config.dart';
import '../core/config/supabase_config.dart';

Future<void>? _initialization;

/// Validates the config (refusing secret keys) and initialises Supabase once.
/// Every caller shares the same future; after a failure the next call tries
/// again (the page may have been fixed and reloaded).
Future<void> ensureSupabaseInitialized() {
  final running = _initialization;
  if (running != null) return running;
  final started = _start();
  _initialization = started;
  started.catchError((Object _) {
    _initialization = null;
  });
  return started;
}

Future<void> _start() async {
  final config = SupabaseConfig.fromEnvironment();
  // A release build without a Turnstile key, or with a secret one, must not start.
  CaptchaConfig.fromEnvironment(isRelease: kReleaseMode);
  await sb.Supabase.initialize(
    url: config.url,
    publishableKey: config.publishableKey,
    authOptions: buildAuthOptions(),
  );
}
