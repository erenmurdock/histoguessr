import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The app language (A7.3). Saved in this browser (`shared_preferences`); a
/// missing or unknown value means Turkish. Reads and writes never throw.
final localeProvider = NotifierProvider<LocaleController, Locale>(
  LocaleController.new,
);

const List<String> supportedLanguageCodes = ['tr', 'en'];

class LocaleController extends Notifier<Locale> {
  static const String key = 'histoguessr.locale.v1';

  bool _chosen = false;

  @override
  Locale build() {
    _load();
    return const Locale('tr');
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final code = prefs.getString(key);
      // A choice made while loading wins over the stored value.
      if (!_chosen && code != null && supportedLanguageCodes.contains(code)) {
        state = Locale(code);
      }
    } on Object {
      // Storage unavailable: the default stays.
    }
  }

  /// Switches the language now and remembers it.
  Future<void> choose(String languageCode) async {
    if (!supportedLanguageCodes.contains(languageCode)) return;
    _chosen = true;
    state = Locale(languageCode);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, languageCode);
    } on Object {
      // Not remembered; the language still changed.
    }
  }
}
