import '../game_error.dart';
import '../json_reader.dart';

/// The "3 nickname changes per 30 days" state (A11.0a).
class NicknameChangeState {
  const NicknameChangeState({required this.changesLeft, this.nextChangeAt});

  factory NicknameChangeState.fromJson(JsonReader r) => NicknameChangeState(
    changesLeft: r.integer('changes_left'),
    nextChangeAt: r.optDateTime('next_change_at'),
  );

  /// 0-3.
  final int changesLeft;

  /// When the next change is possible again; null while [changesLeft] > 0.
  final DateTime? nextChangeAt;
}

/// `set_profile` answer: the caller's own name, avatar and change state.
class ProfileIdentity {
  const ProfileIdentity({
    required this.displayName,
    required this.avatarId,
    required this.nicknameSetAt,
    required this.changes,
  });

  factory ProfileIdentity.fromJson(Object? json) {
    final r = JsonReader.root(json);
    return ProfileIdentity(
      displayName: r.string('display_name'),
      avatarId: r.integer('avatar_id'),
      nicknameSetAt: r.optDateTime('nickname_set_at'),
      changes: NicknameChangeState.fromJson(r.object('nickname')),
    );
  }

  final String displayName;
  final int avatarId;
  final DateTime? nicknameSetAt;
  final NicknameChangeState changes;
}

/// `check_nickname` answer: availability and a reason code only.
class NicknameCheck {
  const NicknameCheck({
    required this.available,
    required this.code,
    required this.normalized,
  });

  factory NicknameCheck.fromJson(Object? json) {
    final r = JsonReader.root(json);
    return NicknameCheck(
      available: r.boolean('available'),
      code: r.optString('code'),
      normalized: r.optString('normalized'),
    );
  }

  final bool available;

  /// `nickname_invalid` | `nickname_reserved` | `nickname_taken` |
  /// `nickname_rate_limited` | null.
  final String? code;

  /// The cleaned form the server would store (spaces trimmed / collapsed).
  final String? normalized;

  /// The reason as a typed error (null when available).
  GameError? get error =>
      code == null ? null : GameError.fromPostgrest(null, code);
}

/// The caller's own profile row (own-readable `profiles`, no RPC): enough
/// for the header avatar and the one-time setup check (A11.0a).
class MyProfile {
  const MyProfile({
    required this.displayName,
    required this.avatarId,
    required this.nicknameSetAt,
  });

  factory MyProfile.fromJson(Object? json) {
    final r = JsonReader.root(json);
    return MyProfile(
      displayName: r.optString('display_name'),
      avatarId: r.optInteger('avatar_id'),
      nicknameSetAt: r.optDateTime('nickname_set_at'),
    );
  }

  final String? displayName;

  /// Null only with a server older than A11.0a.
  final int? avatarId;
  final DateTime? nicknameSetAt;

  /// A permanent account that has not chosen / confirmed its nickname yet.
  bool get needsSetup => nicknameSetAt == null;
}
