export 'session_store_stub.dart'
    if (dart.library.js_interop) 'session_store_web.dart'
    show createSessionStore;

/// Text values that live as long as the browser tab. May throw (storage
/// blocked); callers handle that.
abstract interface class SessionStore {
  String? read(String key);
  void write(String key, String value);
  void remove(String key);
}
