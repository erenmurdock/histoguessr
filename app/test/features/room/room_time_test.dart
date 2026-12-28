import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/models/room_models.dart';
import 'package:histoguessr/features/room/room_clock.dart';
import 'package:histoguessr/features/room/room_schedule.dart';

import '../../helpers/fake_room_server.dart' show ms, sec;
import '../../helpers/room_fixtures.dart';

void main() {
  group('RoomClock', () {
    final zero = DateTime.utc(2027);
    late Duration elapsed;
    late RoomClock clock;
    setUp(() {
      elapsed = Duration.zero;
      clock = RoomClock(() => elapsed);
    });

    /// The server read its clock [up] after [sent].
    void answer(Duration sent, {required Duration up, required Duration down}) {
      elapsed = sent + up + down;
      clock.add(sent: sent, received: elapsed, serverNow: zero.add(sent + up));
    }

    Duration error() => clock.now!.difference(zero.add(elapsed)).abs();

    test('unknown before the first answer', () => expect(clock.now, isNull));

    test('is wrong by at most half the trip', () {
      for (final (up, down) in [(0, 900), (900, 0), (450, 450)]) {
        clock = RoomClock(() => elapsed);
        answer(Duration.zero, up: ms(up), down: ms(down));
        expect(error(), lessThanOrEqualTo(ms(450)));
      }
    });

    test('a quick answer counts, later slow ones do not spoil it', () {
      answer(Duration.zero, up: ms(100), down: ms(900));
      answer(sec(2), up: ms(20), down: ms(20));
      expect(error(), Duration.zero);
      for (var i = 2; i < 8; i++) {
        answer(sec(i * 2), up: ms(100), down: ms(1500));
        expect(error(), Duration.zero);
      }
    });

    test('an old quick answer is forgotten after 8', () {
      answer(Duration.zero, up: ms(5), down: ms(5));
      for (var i = 1; i <= 8; i++) {
        answer(sec(i * 2), up: ms(0), down: ms(200));
      }
      expect(error(), ms(100));
    });

    test('after sleep the old samples are dropped at once', () {
      answer(Duration.zero, up: ms(5), down: ms(5));
      // The server is 10 minutes further, this computer's timer is not.
      final sent = sec(2);
      elapsed = sent + ms(200);
      final truth = zero.add(sent + ms(100) + const Duration(minutes: 10));
      clock.add(sent: sent, received: elapsed, serverNow: truth);
      expect(clock.now!.difference(truth).inMilliseconds, 100);
    });
  });

  group('nextRoomRead', () {
    RoomPhase phase(String name) =>
        RoomSnapshot.fromJson(roomFixtures[name]).phase;
    Duration wait(
      String name,
      DateTime Function(RoomPhase p) from, {
      bool bell = false,
    }) {
      final p = phase(name);
      final last = from(p);
      return nextRoomRead(p, last, bellConnected: bell).difference(last);
    }

    DateTime deadline(RoomPhase p) => (p as PlayingPhase).deadlineAt;

    test('normal pace, slower with a bell', () {
      final any = DateTime.utc(2020);
      for (final name in ['lobby_2', 'playing_2_open', 'result_2']) {
        expect(wait(name, (_) => any), sec(2));
        expect(wait(name, (_) => any, bell: true), sec(10));
      }
    });

    test('exactly at the written moments, bell or not', () {
      for (final bell in [false, true]) {
        for (final (name, at) in <(String, DateTime Function(RoomPhase))>[
          ('countdown_2', (p) => (p as CountdownPhase).startsAt),
          ('playing_2_open', deadline),
          ('result_2', (p) => (p as ResultPhase).endsAt),
          ('finished_2', (p) => (p as FinishedPhase).endsAt),
        ]) {
          expect(
            wait(name, (p) => at(p).subtract(ms(1300)), bell: bell),
            ms(1300),
            reason: name,
          );
        }
      }
    });

    test('from the deadline every 500 ms, and at the end of the grace', () {
      Duration after(int milliseconds) =>
          wait('playing_2_open', (p) => deadline(p).add(ms(milliseconds)));
      expect(after(0), ms(500));
      expect(after(1700), ms(300));
      expect(after(2000), ms(500));
      expect(after(3999), ms(500));
      expect(after(4000), sec(2));
    });
  });
}
