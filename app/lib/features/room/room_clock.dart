/// Server time from the answers, without the clock of the device (which may
/// be minutes wrong or be changed during a game).
///
/// Each answer is one sample: the server read its clock somewhere between
/// sending and receiving, so the middle is wrong by at most half the round
/// trip. Of the last [_keep] samples the one with the shortest trip counts.
class RoomClock {
  RoomClock(this._elapsed);

  static const _keep = 8;

  /// Allowance for clocks that run slightly differently.
  static const _slack = Duration(milliseconds: 100);

  /// Time since some fixed moment; never jumps with the wall clock.
  final Duration Function() _elapsed;
  final List<_Sample> _samples = [];

  void add({
    required Duration sent,
    required Duration received,
    required DateTime serverNow,
  }) {
    final trip = received - sent;
    final sample = _Sample(serverNow.toUtc().subtract(sent + trip ~/ 2), trip);
    // Two samples that cannot both be true: the computer slept (its timer
    // stood still). Only the new one counts from here.
    final best = _best;
    if (best != null &&
        sample.zero.difference(best.zero).abs() >
            (trip + best.trip) ~/ 2 + _slack) {
      _samples.clear();
    }
    _samples.add(sample);
    if (_samples.length > _keep) _samples.removeAt(0);
  }

  _Sample? get _best {
    _Sample? best;
    for (final s in _samples) {
      if (best == null || s.trip <= best.trip) best = s;
    }
    return best;
  }

  /// Null before the first answer.
  DateTime? get now => at(_elapsed());

  /// Server time at the moment [elapsed].
  DateTime? at(Duration elapsed) => _best?.zero.add(elapsed);
}

class _Sample {
  const _Sample(this.zero, this.trip);

  /// Server time when the elapsed time was zero.
  final DateTime zero;
  final Duration trip;
}
