import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'return_path.dart';

/// Why the user left for the provider / mail link (A7.1a).
/// [link] = a guest is being turned into a permanent account (same user id);
/// [signIn] = a normal sign-in (possibly into an existing account).
enum LoginIntent { link, signIn }

class LoginIntentRecord {
  const LoginIntentRecord({required this.intent, required this.returnTo});

  final LoginIntent intent;

  /// Always an app path accepted by [sanitizeReturnPath].
  final String returnTo;
}

/// Keeps the intent and return path across the redirect to Google or the mail
/// link, so nothing user-controlled travels through the provider's redirect.
/// Reads and writes never throw; a broken record gives the safe default.
class LoginIntentStorage {
  const LoginIntentStorage();

  static const String key = 'histoguessr.login_intent.v1';

  Future<void> save(LoginIntentRecord record) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        key,
        jsonEncode({
          'intent': record.intent.name,
          'returnTo': sanitizeReturnPath(record.returnTo),
        }),
      );
    } on Object {
      // Storage unavailable: the default return path is used.
    }
  }

  /// Reads the record (or the default) and removes it.
  Future<LoginIntentRecord> take() async {
    var record = const LoginIntentRecord(
      intent: LoginIntent.signIn,
      returnTo: defaultReturnPath,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (raw != null) {
        final json = jsonDecode(raw);
        if (json is Map) {
          final name = json['intent'];
          final to = json['returnTo'];
          record = LoginIntentRecord(
            intent: name == LoginIntent.link.name
                ? LoginIntent.link
                : LoginIntent.signIn,
            returnTo: sanitizeReturnPath(to is String ? to : null),
          );
        }
      }
      await prefs.remove(key);
    } on Object {
      // Broken or unreadable record: default.
    }
    return record;
  }
}
