import 'dart:convert';

import 'login_intent_storage.dart';
import 'return_path.dart';
import 'session_store.dart';

/// How long a mailed code is valid (Supabase "Email OTP expiration", 900 s);
/// the client forgets the request at the same time.
const Duration loginCodeLifetime = Duration(minutes: 15);

/// A mailed sign-in code the user still has to type (A12.6). Never holds the
/// code itself.
class PendingCode {
  const PendingCode({
    required this.email,
    required this.intent,
    required this.returnTo,
    required this.reauth,
    required this.sentAt,
  });

  final String email;

  /// [LoginIntent.link]: the address is being added to the guest account.
  final LoginIntent intent;

  /// Always an app path accepted by [sanitizeReturnPath].
  final String returnTo;

  /// Requested by a signed-in account confirming itself (`dogrula=1`).
  final bool reauth;
  final DateTime sentAt;

  @override
  String toString() => 'PendingCode(***)';
}

/// Keeps the [PendingCode] in this tab, so the code screen comes back after a
/// reload or after a phone dropped the tab while the user read the mail.
/// Reads and writes never throw; a broken or old record is removed.
class PendingCodeStorage {
  PendingCodeStorage([SessionStore? store])
    : _store = store ?? createSessionStore();

  static const String key = 'histoguessr.pending_code.v1';

  final SessionStore _store;

  void save(PendingCode code) {
    try {
      _store.write(
        key,
        jsonEncode({
          'email': code.email,
          'intent': code.intent.name,
          'returnTo': sanitizeReturnPath(code.returnTo),
          'reauth': code.reauth,
          'sentAt': code.sentAt.toUtc().millisecondsSinceEpoch,
        }),
      );
    } on Object {
      // Storage unavailable: the screen works, it just cannot come back.
    }
  }

  PendingCode? read(DateTime now) {
    final code = _parse();
    if (code != null &&
        !code.sentAt.isAfter(now) &&
        now.difference(code.sentAt) < loginCodeLifetime) {
      return code;
    }
    clear();
    return null;
  }

  PendingCode? _parse() {
    try {
      final json = jsonDecode(_store.read(key) ?? 'null');
      if (json
          case {
            'email': final String email,
            'intent': final String intent,
            'returnTo': final String returnTo,
            'reauth': final bool reauth,
            'sentAt': final int sentAt,
          }
          when email.isNotEmpty) {
        return PendingCode(
          email: email,
          intent: LoginIntent.values.byName(intent),
          returnTo: sanitizeReturnPath(returnTo),
          reauth: reauth,
          sentAt: DateTime.fromMillisecondsSinceEpoch(sentAt, isUtc: true),
        );
      }
    } on Object {
      // Unreadable: treated as missing.
    }
    return null;
  }

  void clear() {
    try {
      _store.remove(key);
    } on Object {
      // Nothing stored, then.
    }
  }
}
