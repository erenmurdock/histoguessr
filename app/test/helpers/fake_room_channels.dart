import 'package:histoguessr/core/realtime/room_channel.dart';

import 'fake_room_server.dart';

/// Realtime as one browser tab sees it: joins are checked by the fake server,
/// messages take a moment, and the connection can drop.
class FakeRoomChannels implements RoomChannels {
  FakeRoomChannels(this.world, this.user) {
    world.server.onRing.add(_deliver);
  }

  final RoomWorld world;
  final String user;

  /// Every channel ever opened, in order.
  final List<FakeRoomChannel> opened = [];

  /// Time a join and a message take.
  Duration join = ms(80);
  Duration delay = ms(150);

  /// Messages get lost although the channel stays joined.
  bool deaf = false;

  /// Joins that are refused whoever asks.
  bool refuseAll = false;
  bool _down = false;

  Iterable<FakeRoomChannel> get alive => opened.where((c) => !c.closed);

  /// The connection: channels are lost, and joined again when it is back.
  set down(bool value) {
    if (value == _down) return;
    _down = value;
    for (final c in alive.toList()) {
      if (value) {
        c.joined = false;
        c.onEvent(RoomChannelEvent.lost);
      } else {
        _join(c);
      }
    }
  }

  @override
  RoomChannel open(
    String topic, {
    required void Function(RoomChannelEvent event) onEvent,
    required void Function(int? version) onRing,
  }) {
    final c = FakeRoomChannel(topic, world.now, onEvent, onRing);
    opened.add(c);
    if (!_down) _join(c);
    return c;
  }

  void _join(FakeRoomChannel c) => world.after(join, () {
    if (c.closed || _down) return;
    c.joined = !refuseAll && world.server.mayListen(user, c.topic);
    c.onEvent(c.joined ? RoomChannelEvent.joined : RoomChannelEvent.refused);
  });

  void _deliver(String topic, int version) {
    for (final c in alive.where((c) => c.joined && c.topic == topic).toList()) {
      if (deaf) continue;
      world.after(delay, () {
        if (!c.closed && c.joined) c.onRing(version);
      });
    }
  }
}

class FakeRoomChannel implements RoomChannel {
  FakeRoomChannel(this.topic, this.openedAt, this.onEvent, this.onRing);

  final String topic;
  final Duration openedAt;
  final void Function(RoomChannelEvent) onEvent;
  final void Function(int?) onRing;
  bool joined = false;
  bool closed = false;

  @override
  void close() => closed = true;
}
