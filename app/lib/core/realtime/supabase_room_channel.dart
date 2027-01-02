import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'room_channel.dart';

/// [RoomChannels] over Supabase Realtime: the only file that touches it.
///
/// The supabase package reconnects a dropped socket, hands a renewed session
/// token to the open channels and closes the socket a while after the last
/// channel is gone. It does NOT try again after a refusal.
class SupabaseRoomChannels implements RoomChannels {
  SupabaseRoomChannels(this._realtime, this._accessToken);

  SupabaseRoomChannels.fromClient(sb.SupabaseClient client)
    : this(client.realtime, () => client.auth.currentSession?.accessToken);

  /// Event name the server rings with (`private.room_ring`).
  static const event = 'room';

  final sb.RealtimeClient _realtime;
  final String? Function() _accessToken;

  @override
  RoomChannel open(
    String topic, {
    required void Function(RoomChannelEvent event) onEvent,
    required void Function(int? version) onRing,
  }) => _SupabaseRoomChannel(_realtime, _accessToken(), topic, onEvent, onRing);
}

class _SupabaseRoomChannel implements RoomChannel {
  _SupabaseRoomChannel(
    this._realtime,
    String? token,
    String topic,
    this._onEvent,
    this._onRing,
  ) {
    try {
      // Private channels are checked while joining: the token goes first.
      if (token != null) _realtime.setAuth(token).ignore();
      _channel = _realtime
          .channel(topic, const sb.RealtimeChannelConfig(private: true))
          .onBroadcast(
            event: SupabaseRoomChannels.event,
            callback: (message) {
              final payload = message['payload'];
              final version = payload is Map ? payload['v'] : null;
              _later(() => _onRing(version is int ? version : null));
            },
          );
      _channel!.subscribe((status, _) => _onStatus(status));
    } on Object {
      _report(RoomChannelEvent.refused);
    }
  }

  final sb.RealtimeClient _realtime;
  final void Function(RoomChannelEvent) _onEvent;
  final void Function(int?) _onRing;
  sb.RealtimeChannel? _channel;
  bool _closed = false;

  void _onStatus(sb.RealtimeSubscribeStatus status) => _report(switch (status) {
    sb.RealtimeSubscribeStatus.subscribed => RoomChannelEvent.joined,
    sb.RealtimeSubscribeStatus.closed => RoomChannelEvent.refused,
    // With the socket gone it is the connection; with an open socket it is
    // the server's answer to this channel.
    sb.RealtimeSubscribeStatus.channelError ||
    sb.RealtimeSubscribeStatus.timedOut =>
      _realtime.isConnected ? RoomChannelEvent.refused : RoomChannelEvent.lost,
  });

  void _report(RoomChannelEvent event) => _later(() => _onEvent(event));

  /// The package calls back while it walks its channel lists; opening or
  /// closing one has to wait until it is done.
  void _later(void Function() call) => scheduleMicrotask(() {
    if (!_closed) call();
  });

  @override
  void close() {
    if (_closed) return;
    _closed = true;
    _channel?.unsubscribe().ignore();
  }
}
