/// Where to go after login when nothing valid was asked for.
const String defaultReturnPath = '/oyna';

final RegExp _visibleAscii = RegExp(r'^[\x21-\x7E]+$');
final RegExp _gamePath = RegExp(r'^/oyun/[A-Za-z0-9-]{1,64}$');
final RegExp _roomPath = RegExp(r'^/oda(/[A-HJKMNP-TV-Z2-9]{6})?$');
final RegExp _adminImagePath = RegExp(
  r'^/admin/gorsel/(yeni|[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})$',
);

/// Turns an untrusted `?donus=` value into an in-app path (A7.1a, S1).
///
/// Only known app paths pass (`/oyna`, `/gunluk`, `/profil`, `/admin`,
/// `/admin/gorsel/yeni|<uuid>`, `/oyun/<id>`,
/// `/oda`, `/oda/<code>`); the result is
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
  if (path == '/oyna' ||
      path == '/gunluk' ||
      path == '/profil' ||
      path == '/admin') {
    return path;
  }
  if (_gamePath.hasMatch(path) ||
      _roomPath.hasMatch(path) ||
      _adminImagePath.hasMatch(path)) {
    return path;
  }
  return defaultReturnPath;
}

/// `/giris?donus=<path>` for [returnTo] (sanitised first). With [reauth] the
/// page asks a signed-in account to sign in again (`&dogrula=1`, A7.3).
String loginLocation(String returnTo, {bool reauth = false}) {
  final safe = sanitizeReturnPath(returnTo);
  return '/giris?donus=${Uri.encodeQueryComponent(safe)}${reauth ? '&dogrula=1' : ''}';
}

/// True only for a query holding exactly one `dogrula=1` (A7.3). Anything
/// else (`0`, `true`, `1x`, `%31`, a repeated key, an empty value) is the
/// normal login. Checked on the raw query so no decoding can widen it.
bool isReauthQuery(String rawQuery) {
  var count = 0;
  var ok = false;
  for (final part in rawQuery.split('&')) {
    if (part == 'dogrula' || part.startsWith('dogrula=')) {
      count++;
      ok = part == 'dogrula=1';
    }
  }
  return count == 1 && ok;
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
