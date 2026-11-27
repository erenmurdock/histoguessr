import 'package:shared_preferences/shared_preferences.dart';

/// Remembers that the first-game tour was seen (A11.0b). Local only: no
/// database, the same for guests and signed-in players. Failures never
/// surface: a read that fails counts as "seen" (never nag), a failed write is
/// ignored.
abstract interface class OnboardingStorage {
  Future<bool> isSeen();

  Future<void> markSeen();
}

/// Browser storage through `shared_preferences` (localStorage on web).
class SharedPrefsOnboardingStorage implements OnboardingStorage {
  const SharedPrefsOnboardingStorage();

  static const String key = 'histoguessr.onboarding_tour.v1';

  @override
  Future<bool> isSeen() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(key) ?? false;
    } on Object {
      return true;
    }
  }

  @override
  Future<void> markSeen() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, true);
    } on Object {
      // Not remembering is fine.
    }
  }
}
