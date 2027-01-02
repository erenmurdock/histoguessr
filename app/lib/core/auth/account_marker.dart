import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import 'auth_gateway.dart';

/// Tells the static home page that an account is signed in (R1), so that its
/// menu says "Profil" instead of "Giriş yap" (landing/account.js). The stored
/// value is only `true`: no id, name, address or token. Removed for guests
/// and on sign-out. Storage errors are ignored; a stale mark is harmless, as
/// `/profil` sends a guest to the login page.
class AccountMarker {
  const AccountMarker();

  static const String key = 'histoguessr.account.v1';

  /// Follows the session: an account leaves the mark, a guest or no session
  /// takes it away.
  Future<void> sync(AuthSnapshot? session) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (session != null && !session.isAnonymous) {
        if (prefs.getBool(key) != true) await prefs.setBool(key, true);
      } else if (prefs.containsKey(key)) {
        await prefs.remove(key);
      }
    } on Object {
      // The link of the home page is a convenience.
    }
  }

  Future<void> clear() => sync(null);
}
