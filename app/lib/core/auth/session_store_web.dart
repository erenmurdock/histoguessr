import 'package:web/web.dart' as web;

import 'session_store.dart';

/// The browser's `sessionStorage`: this tab only. It survives a reload and a
/// tab the phone dropped from memory, and is gone when the tab is closed.
class _WebSessionStore implements SessionStore {
  @override
  String? read(String key) => web.window.sessionStorage.getItem(key);

  @override
  void write(String key, String value) =>
      web.window.sessionStorage.setItem(key, value);

  @override
  void remove(String key) => web.window.sessionStorage.removeItem(key);
}

SessionStore createSessionStore() => _WebSessionStore();
