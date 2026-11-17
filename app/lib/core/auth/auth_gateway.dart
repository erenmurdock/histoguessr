import 'package:supabase_flutter/supabase_flutter.dart' as sb;

/// Identity flow behind an abstraction (fakes in tests).
abstract class AuthGateway {
  String? get currentUserId;
  bool get isAnonymous;

  /// Creates an anonymous session.
  Future<void> signInAnonymously();
}

/// Who is signed in; only a short id prefix is meant for display.
class SessionInfo {
  const SessionInfo({required this.userId, required this.isAnonymous});

  final String userId;
  final bool isAnonymous;

  /// First 8 characters of the user id (safe to show in dev tools).
  String get shortId => userId.length <= 8 ? userId : userId.substring(0, 8);
}

class AuthFailure implements Exception {
  const AuthFailure(this.cause);

  final Object cause;

  @override
  String toString() => 'AuthFailure: $cause';
}

/// Signs in anonymously only when there is no session yet.
Future<SessionInfo> ensureSession(AuthGateway gateway) async {
  if (gateway.currentUserId == null) {
    try {
      await gateway.signInAnonymously();
    } on Object catch (e) {
      throw AuthFailure(e);
    }
  }
  final id = gateway.currentUserId;
  if (id == null) throw const AuthFailure('no session after sign-in');
  return SessionInfo(userId: id, isAnonymous: gateway.isAnonymous);
}

/// supabase_flutter implementation (default session persistence).
class SupabaseAuthGateway implements AuthGateway {
  SupabaseAuthGateway(this._auth);

  final sb.GoTrueClient _auth;

  @override
  String? get currentUserId => _auth.currentUser?.id;

  @override
  bool get isAnonymous => _auth.currentUser?.isAnonymous ?? false;

  @override
  Future<void> signInAnonymously() async {
    await _auth.signInAnonymously();
  }
}
