/// What a room channel reports. Never an error object: the reason does not
/// matter to anybody, and it could carry the channel's name.
enum RoomChannelEvent {
  /// The server let us in; messages arrive from here on.
  joined,

  /// The connection dropped. It comes back by itself ([joined] again).
  lost,

  /// The server said no, or ended the channel. Nothing more will come: close
  /// it and open a new one later.
  refused,
}

/// One joined (or joining) channel.
abstract interface class RoomChannel {
  /// Leaves the channel. Nothing is reported after this; safe to repeat.
  void close();
}

/// Opens the channels a room rings on (A13.7). Listening only: nothing is
/// ever sent, and who else listens is not asked for.
abstract interface class RoomChannels {
  /// [topic] as the server gave it. [onRing] gets the room's version, or null
  /// when the message carries none. Never throws and never calls back before
  /// it has returned.
  RoomChannel open(
    String topic, {
    required void Function(RoomChannelEvent event) onEvent,
    required void Function(int? version) onRing,
  });
}
