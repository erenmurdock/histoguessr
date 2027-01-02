/// What the bell says. It never carries content: the state is always read
/// with `get_room_state`.
enum RoomBellEvent {
  /// Connected: the safety poll may slow down.
  up,

  /// Not connected: back to the normal pace.
  down,

  /// Something changed: read now.
  ring,
}

/// "Something changed" signal for one room.
abstract class RoomBell {
  Stream<RoomBellEvent> listen(String roomId);
}

/// A bell that rings on a secret channel (A13.7). The channel's name comes
/// with every `get_room_state` answer and changes when somebody leaves.
abstract class KeyedRoomBell implements RoomBell {
  /// What the client knows now, for the stream of [roomId]. Called often (it
  /// is also the bell's only sense of passing time); does nothing when nothing
  /// is due. [topic] null = no bell for now.
  void update(String roomId, {required String? topic, required int version});
}

/// No bell: the controller polls.
class SilentRoomBell implements RoomBell {
  const SilentRoomBell();

  @override
  Stream<RoomBellEvent> listen(String roomId) => const Stream.empty();
}
