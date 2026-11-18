/// Where to go after login when nothing valid was asked for.
const String defaultReturnPath = '/oyna';

final RegExp _visibleAscii = RegExp(r'^[\x21-\x7E]+$');
final RegExp _gamePath = RegExp(r'^/oyun/[A-Za-z0-9-]{1,64}$');

/// Turns an untrusted `?donus=` value into an in-app path (A7.1a, S1).
///
/// Only known app paths pass (`/oyna`, `/gunluk`, `/oyun/<id>`); the result is
/// rebuilt from the match, so no query, fragment, host or scheme survives.
/// Anything else (absolute URLs, `//host`, backslashes, any percent encoding,
/// control characters, `/giris…` which would loop) gives [defaultReturnPath].
String sanitizeReturnPath(String? raw) {
  if (raw == null || raw.isEmpty || raw.length > 200) return defaultReturnPath;
  if (!_visibleAscii.hasMatch(raw)) return defaultReturnPath;
  if (raw.contains(r'\') || raw.contains('%')) return defaultReturnPath;
  if (!raw.startsWith('/') || raw.startsWith('//')) return defaultReturnPath;
  var end = raw.length;
  for (final stop in const ['?', '#']) {
    final i = raw.indexOf(stop);
    if (i >= 0 && i < end) end = i;
  }
  final path = raw.substring(0, end);
  if (path == '/oyna' || path == '/gunluk') return path;
  if (_gamePath.hasMatch(path)) return path;
  return defaultReturnPath;
}

/// `/giris?donus=<path>` for [returnTo] (sanitised first).
String loginLocation(String returnTo) {
  final safe = sanitizeReturnPath(returnTo);
  return '/giris?donus=${Uri.encodeQueryComponent(safe)}';
}

/// True when [uri] carries auth redirect parameters (query or fragment).
bool hasAuthParams(Uri uri) {
  const keys = {
    'code',
    'error',
    'error_code',
    'error_description',
    'access_token',
  };
  if (uri.queryParameters.keys.any(keys.contains)) return true;
  if (uri.fragment.isEmpty) return false;
  try {
    return Uri.splitQueryString(uri.fragment).keys.any(keys.contains);
  } on FormatException {
    return false;
  }
}
