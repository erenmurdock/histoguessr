import 'package:flutter/foundation.dart' show FlutterError;
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show RealtimeSubscribeException;

import '../api/game_error.dart';
import '../auth/auth_error.dart';
import '../auth/mfa_service.dart';
import '../captcha/captcha_provider.dart';
import '../upload/upload_error.dart';

/// Privacy filter for everything that leaves for Sentry (A10.2a). Pure and
/// unit tested. Rules: only unexpected failures are reported; no user, IP,
/// request body/headers/cookies, no query strings or ids in addresses, no
/// network breadcrumbs, no app data (answers, hints, stories) in any field.

/// Expected business / user-input failures that the UI already handles. They
/// are NOT sent. [ApiParseException] (a response outside the contract) is a
/// real bug and IS sent (also in its mapped form, [ParseError]); [NetworkError]
/// is a [GameError] and is dropped (the user's connection).
bool shouldDrop(Object? error) =>
    (error is GameError && error is! ParseError) ||
    error is ImageUploadError ||
    error is AuthError ||
    error is MfaError ||
    error is CaptchaException ||
    _isSocketFailure(error);

/// The room bell's connection (A13.7) is the user's connection too. Its error
/// classes live in packages we do not depend on; what they print is fixed,
/// unlike a class name in a release build.
bool _isSocketFailure(Object? error) =>
    error is RealtimeSubscribeException ||
    error is Exception && error.toString().startsWith('WebSocket');

const String _redacted = '[redacted]';

final RegExp _uuid = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);
final RegExp _storageKey = RegExp(r'^[0-9a-f]{32}(\.[a-z]{3,4})?$');

final List<RegExp> _textSecrets = [
  RegExp(
    r'[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}',
  ),
  RegExp(r'[\w.+-]+@[\w-]+(\.[\w-]+)+'),
  RegExp(r'eyJ[\w-]+\.[\w-]+\.[\w-]*'),
  RegExp(r'sb_(publishable|secret)_[\w-]+'),
  RegExp(r'\b[0-9a-f]{32}(\.[a-z]{3,4})?\b'),
];

/// Replaces ids, e-mail addresses, tokens and storage keys in free text.
String redactText(String text) {
  var out = text;
  for (final re in _textSecrets) {
    out = out.replaceAll(re, _redacted);
  }
  return out;
}

/// Path with ids masked: `/oyun/<id>` -> `/oyun/:id`, `/admin/gorsel/<id>` ->
/// `/admin/gorsel/:id` (the fixed `yeni` and `toplu` pages stay), and any UUID
/// or storage-key segment -> `:id`.
String maskPath(String path) {
  final segments = path.split('/');
  for (var i = 0; i < segments.length; i++) {
    final s = segments[i];
    if (s.isEmpty) continue;
    final prev = i > 0 ? segments[i - 1] : '';
    if (prev == 'oda') {
      // A room code lets anybody in.
      segments[i] = ':kod';
      continue;
    }
    final afterGame = prev == 'oyun';
    final afterAdminImage =
        prev == 'gorsel' && s != 'yeni' && s != 'toplu' && i >= 2;
    if (afterGame ||
        afterAdminImage ||
        _uuid.hasMatch(s) ||
        _storageKey.hasMatch(s)) {
      segments[i] = ':id';
    }
  }
  return segments.join('/');
}

/// Address without query string and fragment, with a masked path. Not a
/// parseable address -> a constant.
String maskUrl(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null) return _redacted;
  final path = maskPath(uri.path);
  if (!uri.hasScheme && uri.host.isEmpty) return path;
  final port = uri.hasPort ? ':${uri.port}' : '';
  return '${uri.scheme}://${uri.host}$port$path';
}

/// Breadcrumb categories that may carry text, bodies or responses.
const Set<String> _droppedCrumbCategories = {
  'http',
  'xhr',
  'fetch',
  'console',
  'log',
  'ui.input',
  'ui.click',
  'ui.scroll',
  'user',
};

/// Null drops the breadcrumb.
Breadcrumb? scrubBreadcrumb(Breadcrumb? crumb, [Hint? hint]) {
  if (crumb == null) return null;
  final category = crumb.category;
  if (category != null && _droppedCrumbCategories.contains(category)) {
    return null;
  }
  if (crumb.type == 'http') return null;
  // Whatever is kept carries no data map; navigation keeps a masked route.
  final route = category == 'navigation' ? _navigationRoute(crumb.data) : null;
  return Breadcrumb(
    message: crumb.message == null ? null : redactText(crumb.message!),
    category: category,
    type: crumb.type,
    level: crumb.level,
    timestamp: crumb.timestamp,
    data: route == null ? null : {'to': route},
  );
}

String? _navigationRoute(Map<String, dynamic>? data) {
  final to = data?['to'];
  return to is String ? maskUrl(to) : null;
}

/// Null drops the event.
SentryEvent? scrubEvent(SentryEvent event, [Hint? hint]) {
  if (shouldDrop(event.throwable)) return null;

  // Only the (masked) address survives of the request.
  final url = event.request?.url;
  event.request = url == null ? null : SentryRequest(url: maskUrl(url));
  event.user = null;
  // ignore: deprecated_member_use
  event.extra = null;
  event.tags = null;
  event.culprit = null;
  event.serverName = null;
  event.transaction = event.transaction == null
      ? null
      : maskPath(event.transaction!);
  if (event.message != null) {
    final m = event.message!;
    event.message = SentryMessage(
      redactText(m.formatted),
      template: m.template == null ? null : redactText(m.template!),
    );
  }
  for (final e in event.exceptions ?? const <SentryException>[]) {
    final value = e.value;
    if (value != null) e.value = redactText(value);
  }
  event.breadcrumbs = [
    for (final b in event.breadcrumbs ?? const <Breadcrumb>[])
      ?scrubBreadcrumb(b),
  ];
  return event;
}

/// Flutter layout assertions (RenderFlex overflow, unbounded constraints, a
/// box that was not laid out). They only exist in debug builds, where they are
/// a developer's problem, not an error report.
final RegExp _layoutAssertion = RegExp(
  r'overflowed by|RenderBox was not laid out|forces an infinite|'
  r'unbounded (height|width)|was given an infinite|'
  r'RenderFlex children have non-zero flex',
  caseSensitive: false,
);

bool isLayoutAssertion(SentryEvent event) {
  final error = event.throwable;
  if (error is FlutterError && _layoutAssertion.hasMatch(error.toString())) {
    return true;
  }
  for (final e in event.exceptions ?? const <SentryException>[]) {
    final value = e.value;
    if (value != null && _layoutAssertion.hasMatch(value)) return true;
  }
  final message = event.message?.formatted;
  return message != null && _layoutAssertion.hasMatch(message);
}

/// The `beforeSend` callback: [scrubEvent], and in a debug build also dropping
/// layout assertions (a release build cannot produce them).
SentryEvent? Function(SentryEvent, Hint) beforeSendFor({
  required bool debugBuild,
}) => (event, hint) {
  if (debugBuild && isLayoutAssertion(event)) return null;
  return scrubEvent(event, hint);
};
