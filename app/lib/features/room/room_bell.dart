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

/// "Something changed" signal for one room. A13.7 plugs Realtime in here.
abstract class RoomBell {
  Stream<RoomBellEvent> listen(String roomId);
}

/// No bell: the controller polls.
class SilentRoomBell implements RoomBell {
  const SilentRoomBell();

  @override
  Stream<RoomBellEvent> listen(String roomId) => const Stream.empty();
}
