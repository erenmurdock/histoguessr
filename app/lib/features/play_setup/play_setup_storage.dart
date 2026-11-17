import 'package:shared_preferences/shared_preferences.dart';

import 'play_setup_state.dart';

/// Remembers the last Free Play setup. Failures never surface: a read that
/// fails or finds junk gives null (defaults), a failed write is ignored.
abstract interface class PlaySetupStorage {
  Future<PlaySetup?> load();

  Future<void> save(PlaySetup setup);
}

/// Browser storage through `shared_preferences` (localStorage on web).
class SharedPrefsPlaySetupStorage implements PlaySetupStorage {
  const SharedPrefsPlaySetupStorage();

  static const String key = 'histoguessr.play_setup.v1';

  @override
  Future<PlaySetup?> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return PlaySetup.tryDecode(prefs.getString(key));
    } on Object {
      return null;
    }
  }

  @override
  Future<void> save(PlaySetup setup) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, setup.encode());
    } on Object {
      // Not remembering is fine.
    }
  }
}
