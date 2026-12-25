import 'session_store.dart';

/// Outside the browser: memory only, gone with the instance.
class MemorySessionStore implements SessionStore {
  final Map<String, String> _values = {};

  @override
  String? read(String key) => _values[key];

  @override
  void write(String key, String value) => _values[key] = value;

  @override
  void remove(String key) => _values.remove(key);
}

SessionStore createSessionStore() => MemorySessionStore();
