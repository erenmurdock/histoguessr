import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/profile/avatars.dart';
import '../../core/profile/nickname.dart';

/// How a guest wants to look in rooms (A13.5), kept in this browser. Null =
/// what the server gave them.
class RoomIdentity {
  const RoomIdentity({this.name, this.avatarId, this.appliedRoomId});

  static const RoomIdentity none = RoomIdentity();

  final String? name;
  final int? avatarId;

  /// The room that already got it: a reload does not send it again.
  final String? appliedRoomId;

  RoomIdentity appliedTo(String roomId) =>
      RoomIdentity(name: name, avatarId: avatarId, appliedRoomId: roomId);

  String encode() =>
      jsonEncode({'name': name, 'avatar': avatarId, 'room': appliedRoomId});

  /// Anything unusable counts as not chosen.
  static RoomIdentity decode(String? raw) {
    if (raw == null) return none;
    try {
      final json = jsonDecode(raw);
      if (json is! Map<String, dynamic>) return none;
      final name = json['name'];
      final avatar = json['avatar'];
      final room = json['room'];
      return RoomIdentity(
        name: name is String && nicknameProblem(name) == null
            ? cleanNickname(name)
            : null,
        avatarId: avatar is int && isValidAvatarId(avatar) ? avatar : null,
        appliedRoomId: room is String ? room : null,
      );
    } on Object {
      return none;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is RoomIdentity &&
      other.name == name &&
      other.avatarId == avatarId &&
      other.appliedRoomId == appliedRoomId;

  @override
  int get hashCode => Object.hash(name, avatarId, appliedRoomId);
}

/// Failures never surface: nothing read = nothing chosen.
abstract interface class RoomIdentityStorage {
  Future<RoomIdentity> load();

  Future<void> save(RoomIdentity identity);
}

class SharedPrefsRoomIdentityStorage implements RoomIdentityStorage {
  const SharedPrefsRoomIdentityStorage();

  static const String key = 'histoguessr.room_identity.v1';

  @override
  Future<RoomIdentity> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return RoomIdentity.decode(prefs.getString(key));
    } on Object {
      return RoomIdentity.none;
    }
  }

  @override
  Future<void> save(RoomIdentity identity) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, identity.encode());
    } on Object {
      // Not remembering is fine.
    }
  }
}

final roomIdentityStorageProvider = Provider<RoomIdentityStorage>(
  (ref) => const SharedPrefsRoomIdentityStorage(),
);
