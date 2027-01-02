import 'dart:async';

import '../../core/realtime/room_channel.dart';
import 'room_bell.dart';
import 'room_schedule.dart';

/// The real bell: joins the room's channel and says when to read.
///
/// It is allowed to fail in every way; the worst it can do is to report
/// [RoomBellEvent.down], and the controller polls as if there were no bell.
class RealtimeRoomBell implements KeyedRoomBell {
  RealtimeRoomBell(this._channels, this._elapsed);

  final RoomChannels _channels;
  final Duration Function() _elapsed;
  final Map<String, _Line> _lines = {};

  @override
  Stream<RoomBellEvent> listen(String roomId) {
    final line = _Line(_channels, _elapsed);
    _lines[roomId]?.close();
    _lines[roomId] = line;
    line.out.onCancel = () {
      line.close();
      if (identical(_lines[roomId], line)) _lines.remove(roomId);
    };
    return line.out.stream;
  }

  @override
  void update(String roomId, {required String? topic, required int version}) =>
      _lines[roomId]?.update(topic, version);
}

/// One page listening to one room.
class _Line {
  _Line(this._channels, this._elapsed);

  final RoomChannels _channels;
  final Duration Function() _elapsed;
  final out = StreamController<RoomBellEvent>();
  bool _over = false;

  String? _topic;

  /// On [_topic], joined or still joining.
  RoomChannel? _channel;
  bool _joined = false;

  /// On the topic before; kept until the new one is joined.
  RoomChannel? _old;
  bool _up = false;

  int _refusals = 0;
  Duration _openFrom = Duration.zero;

  /// Newest version the client has, and the newest one that rang.
  int _known = 0;
  int _heard = 0;

  /// A version that was found by reading and should have rung by then.
  Duration? _ringDue;
  Duration _joinedAt = Duration.zero;

  void update(String? topic, int version) {
    if (_over) return;
    final now = _elapsed();
    if (topic != _topic) _change(topic);
    if (version > _known) {
      _known = version;
      // Changes from around the join may have rung before we were in.
      if (_up &&
          version > _heard &&
          now - _joinedAt >= RoomTimes.ringPatience) {
        _ringDue ??= now + RoomTimes.ringPatience;
      }
    }
    final due = _ringDue;
    if (due != null && now >= due) {
      // Connected, but deaf: poll until it is heard again.
      _ringDue = null;
      _say(up: false);
    }
    if (topic != null && _channel == null && now >= _openFrom) _open(topic);
  }

  void _change(String? topic) {
    _topic = topic;
    _refusals = 0;
    _openFrom = Duration.zero;
    _ringDue = null;
    // The new channel first, then the old one goes: no gap in between.
    if (_joined) {
      _old?.close();
      _old = _channel;
    } else {
      _channel?.close();
    }
    _channel = null;
    _joined = false;
    if (topic == null) _dropOld();
    _say(up: false);
  }

  void _open(String topic) {
    late final RoomChannel channel;
    channel = _channels.open(
      topic,
      onEvent: (event) {
        if (!_over) _onEvent(channel, event);
      },
      onRing: (version) {
        if (!_over) _onRing(version);
      },
    );
    _channel = channel;
  }

  void _onEvent(RoomChannel channel, RoomChannelEvent event) {
    if (!identical(channel, _channel)) {
      // The old topic is closed to everybody by now: no need to go back.
      if (identical(channel, _old) && event != RoomChannelEvent.joined) {
        _dropOld();
      }
      return;
    }
    _ringDue = null;
    switch (event) {
      case RoomChannelEvent.joined:
        _joined = true;
        _refusals = 0;
        _joinedAt = _elapsed();
        _dropOld();
        _say(up: true);
      case RoomChannelEvent.lost:
        _joined = false;
        _say(up: false);
      case RoomChannelEvent.refused:
        _joined = false;
        channel.close();
        _channel = null;
        final often = ++_refusals >= RoomTimes.bellRefusals;
        if (often) _refusals = 0;
        _openFrom =
            _elapsed() + (often ? RoomTimes.bellPause : RoomTimes.bellRetry);
        _say(up: false);
    }
  }

  void _onRing(int? version) {
    if (version != null && version > _heard) _heard = version;
    if (_heard >= _known) _ringDue = null;
    if (_joined && !_up) {
      // Not deaf after all. Being up makes the controller read.
      _joinedAt = _elapsed();
      _say(up: true);
    } else if (version == null || version > _known) {
      out.add(RoomBellEvent.ring);
    }
  }

  void _say({required bool up}) {
    if (up == _up) return;
    _up = up;
    out.add(up ? RoomBellEvent.up : RoomBellEvent.down);
  }

  void _dropOld() {
    _old?.close();
    _old = null;
  }

  void close() {
    if (_over) return;
    _over = true;
    _channel?.close();
    _channel = null;
    _dropOld();
    unawaited(out.close());
  }
}
