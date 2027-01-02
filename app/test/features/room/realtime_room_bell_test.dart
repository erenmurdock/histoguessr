import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/auth/auth_gateway.dart';
import 'package:histoguessr/core/map/geo_point.dart';
import 'package:histoguessr/features/room/room_schedule.dart';
import 'package:histoguessr/features/room/room_state.dart';

import '../../helpers/fake_room_server.dart';
import '../../helpers/room_fixtures.dart';

const _pin = GeoPoint(41, 29);
const _state = 'get_room_state';

void main() {
  late RoomWorld world;
  late FakeRoomServer server;

  setUp(() {
    world = RoomWorld();
    server = world.server..enter('friend');
  });
  tearDown(() {
    for (final c in world.clients) {
      c.close();
      expect(c.channels.alive, isEmpty, reason: 'a channel stayed open');
    }
    expect(world.ticking, 0);
  });

  /// In the room, with the bell connected and everything quiet.
  Future<RoomClient> enter([String user = 'owner']) async {
    final c = world.open(user, realBell: true);
    await world.until(() => c.state is RoomActive);
    await world.run(sec(4));
    expect(c.channels.alive.single.joined, isTrue);
    return c;
  }

  /// The room changes for a reason that has nothing to do with the player.
  void change() => server.version++;

  bool phaseIs<T extends RoomPhase>(RoomClient c) => switch (c.state) {
    RoomActive(:final phase) => phase is T,
    _ => false,
  };

  Future<int> reads(RoomClient c, Duration time) async {
    final n = c.count(_state);
    await world.run(time);
    return c.count(_state) - n;
  }

  group('entering', () {
    test('asks for the channel, joins it, slows down', () async {
      final c = await enter();
      expect(server.lastParams['join_room']!.keys, isNot(contains('p_bell')));
      expect(server.lastParams[_state]!['p_bell'], isTrue);
      expect(c.channels.opened.single.topic, server.topic);
      expect(await reads(c, sec(60)), inInclusiveRange(5, 7));
    });

    test('the channel is asked for right after entering', () async {
      final c = world.open('owner', realBell: true);
      await world.until(() => c.state is RoomActive);
      await world.run(ms(200));
      expect(c.channels.opened, hasLength(1));
    });

    test('the plain bell leaves the request as it was', () async {
      final c = world.open('owner');
      await world.until(() => c.state is RoomActive);
      await world.run(sec(5));
      expect(server.lastParams[_state]!.keys, ['p_room_id', 'p_known_version']);
    });

    test('no bell on the server: every 2 s, no channel', () async {
      server.bellOn = false;
      final c = world.open('owner', realBell: true);
      await world.until(() => c.state is RoomActive);
      expect(await reads(c, sec(60)), inInclusiveRange(27, 31));
      expect(c.channels.opened, isEmpty);
    });

    test('the name of the channel is in no state and no text', () async {
      final c = await enter();
      change();
      await world.run(sec(1));
      expect(
        leaves(c.active).whereType<String>(),
        isNot(contains(server.topic)),
      );
      final reply = RoomReply.fromJson(server.lastAnswer[_state]);
      expect((reply as RoomBellInfo).bell, server.topic);
      expect('$reply', isNot(contains('room:')));
      expect(reply.props, isNot(contains(server.topic)));
    });
  });

  group('ringing', () {
    test('one ring is one request, and the state comes from it', () async {
      final c = await enter();
      final n = c.count(_state);
      server.enter('late');
      await world.run(ms(160));
      // Only asked so far: the ring itself changed nothing.
      expect(c.count(_state), n + 1);
      expect(c.active.players, hasLength(2));
      await world.run(ms(500));
      expect(c.active.players, hasLength(3));
      expect(c.count(_state), n + 1);
    });

    test('a shower of rings is at most two requests', () async {
      final c = await enter();
      final n = c.count(_state);
      for (var i = 0; i < 8; i++) {
        change();
        await world.run(ms(8));
      }
      await world.run(sec(1));
      expect(c.count(_state) - n, 2);
      expect(c.mostOpen[_state], 1);
    });

    test('the echo of an own action asks nothing', () async {
      final c = await enter();
      final n = c.count(_state);
      unawaited(c.room.setReady(true));
      await world.run(sec(2));
      expect(c.active.players.first.ready, isTrue);
      expect(c.count(_state), n);
    });

    test('an old or a broken message', () async {
      final c = await enter();
      final ring = c.channels.alive.single.onRing;
      final n = c.count(_state);
      ring(server.version);
      ring(1);
      await world.run(ms(500));
      expect(c.count(_state), n);
      ring(null); // no version: better ask once too often
      await world.run(ms(500));
      expect(c.count(_state), n + 1);
    });
  });

  group('when it fails', () {
    test('dropped: every 2 s; back: slow again, one read at once', () async {
      final c = await enter();
      c.channels.down = true;
      expect(await reads(c, sec(30)), inInclusiveRange(13, 16));
      expect(c.active.link, RoomLink.online);
      c.channels.down = false;
      await world.run(ms(90));
      expect(c.open[_state], 1);
      await world.run(sec(1));
      expect(await reads(c, sec(60)), inInclusiveRange(5, 7));
      expect(c.channels.opened, hasLength(1));
    });

    test('deaf: a missed ring is noticed, the next one heals it', () async {
      final c = await enter();
      c.channels.deaf = true;
      change();
      // The safety poll finds the change within 10 s; 3 s later it is clear
      // that nothing rang for it.
      await world.run(sec(14));
      expect(await reads(c, sec(30)), inInclusiveRange(13, 16));
      c.channels.deaf = false;
      change();
      await world.run(sec(1));
      expect(await reads(c, sec(60)), inInclusiveRange(5, 7));
    });

    test('a slow but working bell is not called deaf', () async {
      final c = await enter();
      c.channels.delay = sec(2);
      for (var i = 0; i < 5; i++) {
        change();
        c.room.retry(); // reads before the ring is here
        await world.run(sec(5));
      }
      expect(await reads(c, sec(60)), inInclusiveRange(5, 7));
    });

    test('refused: three tries, a minute of rest, then again', () async {
      final c = world.open('owner', realBell: true);
      c.channels.refuseAll = true;
      await world.until(() => c.state is RoomActive);
      await world.run(sec(50));
      expect(c.channels.opened, hasLength(3));
      expect(c.channels.alive, isEmpty);
      expect(await reads(c, sec(10)), inInclusiveRange(4, 6));
      c.channels.refuseAll = false;
      await world.run(sec(20));
      expect(c.channels.opened, hasLength(4));
      expect(c.channels.alive.single.joined, isTrue);
      final tries = [for (final o in c.channels.opened) o.openedAt];
      expect(tries[1] - tries[0], greaterThanOrEqualTo(RoomTimes.bellRetry));
      expect(tries[3] - tries[2], greaterThanOrEqualTo(RoomTimes.bellPause));
    });

    test('switched off and on in the middle', () async {
      final c = await enter();
      server.bellOn = false;
      // At the next safety poll.
      await world.run(sec(11));
      expect(c.channels.alive, isEmpty);
      expect(await reads(c, sec(20)), inInclusiveRange(8, 11));
      server.bellOn = true;
      await world.run(sec(3));
      expect(c.channels.alive.single.joined, isTrue);
      expect(await reads(c, sec(60)), inInclusiveRange(5, 7));
    });
  });

  group('a new channel', () {
    test('somebody leaves: new one first, nothing missed or shown', () async {
      server.enter('third');
      final c = await enter();
      final old = c.channels.alive.single;
      c.channels.join = sec(1);
      server.leave('friend');
      await world.run(ms(300));
      // Joining the new one while the old one is still there.
      expect(c.channels.alive, hasLength(2));
      // A change in between rings on a channel we are not in yet.
      server.enter('fourth');
      await world.run(ms(1200));
      expect(old.closed, isTrue);
      expect(c.channels.alive.single.topic, server.topic);
      expect(c.active.players, hasLength(3));
      for (final s in c.history.whereType<RoomActive>()) {
        expect(s.link, RoomLink.online);
      }
      await world.run(sec(3));
      expect(await reads(c, sec(60)), inInclusiveRange(5, 7));
    });

    test('two leave right after each other', () async {
      server
        ..enter('third')
        ..enter('fourth');
      final c = await enter();
      server.leave('friend');
      await world.run(ms(260));
      server.leave('third');
      await world.run(sec(6));
      expect(c.channels.alive.single.topic, server.topic);
      expect(c.channels.alive.single.joined, isTrue);
      expect(c.active.players, hasLength(2));
    });

    test('an answer from before does not bring the old name back', () async {
      server.enter('third');
      final c = await enter();
      c.slowReply[_state] = sec(9); // given up after 6 s
      change();
      await world.run(ms(300));
      server.leave('friend');
      await world.run(sec(12));
      expect(c.channels.alive.single.topic, server.topic);
      expect(c.channels.opened, hasLength(2));
    });

    test('the removed player hears the last ring and is gone', () async {
      final c = await enter('friend');
      server.leave('friend', 'kicked');
      await world.run(ms(300));
      expect(c.state, const RoomEnded(RoomEnd.kicked));
      expect(c.channels.alive, isEmpty);
    });
  });

  group('no channel stays open', () {
    Future<void> over(RoomClient c) async {
      expect(c.channels.alive, isEmpty);
      final n = c.calls.length;
      await world.run(sec(70));
      expect(c.calls.length, n);
      expect(c.channels.alive, isEmpty);
    }

    test('left', () async {
      final c = await enter();
      unawaited(c.room.leave());
      await world.run(ms(200));
      expect(c.state, const RoomEnded(RoomEnd.left));
      await over(c);
    });

    test('left in another tab', () async {
      final c = await enter();
      server.leave('owner');
      await world.run(ms(400));
      expect(c.state, const RoomEnded(RoomEnd.leftElsewhere));
      await over(c);
    });

    test('the room closed', () async {
      final c = await enter();
      server.close();
      await world.run(ms(400));
      expect(c.state, const RoomEnded(RoomEnd.closed));
      await over(c);
    });

    test('another account, signed out', () async {
      final a = await enter();
      a.auth.set(const AuthSnapshot(userId: 'other', isAnonymous: false));
      await world.run(ms(10));
      await over(a);
      final b = await enter();
      b.auth.set(null);
      await world.run(ms(10));
      await over(b);
    });

    test('the page closed, also while joining', () async {
      final a = await enter();
      a.close();
      await over(a);
      final b = world.open('friend', realBell: true)..channels.join = sec(5);
      await world.until(() => b.channels.opened.isNotEmpty);
      b.close();
      await over(b);
      world.clients.clear();
    });
  });

  group('early end of a round', () {
    Future<RoomClient> secondRound({required bool friendPlays}) async {
      final c = await enter();
      server.start();
      await world.until(() => phaseIs<PlayingPhase>(c));
      if (friendPlays) server.guess('friend');
      await world.until(() => phaseIs<ResultPhase>(c));
      await world.until(() => phaseIs<PlayingPhase>(c));
      await world.run(sec(2));
      return c;
    }

    test('whoever is missing also missed the last round: 2 s', () async {
      final c = await secondRound(friendPlays: false);
      // Nobody has guessed: the round runs its full time anyway.
      expect(await reads(c, sec(20)), lessThan(4));
      c.room.setPin(_pin);
      c.room.submitGuess();
      await world.run(sec(1));
      expect(await reads(c, sec(20)), inInclusiveRange(8, 11));
    });

    test('a player who was there last time: slow', () async {
      final c = await secondRound(friendPlays: true);
      c.room.setPin(_pin);
      c.room.submitGuess();
      await world.run(sec(1));
      expect(await reads(c, sec(20)), lessThan(4));
    });
  });

  group('a full game of 5 rounds', () {
    /// Everybody plays; the owner's guess goes out after 20 s, the friend's
    /// at [friendAfter]; null = the friend lets every round run out.
    Future<(int, double)> play(
      RoomClient c, {
      Duration? friendAfter = const Duration(seconds: 30),
      void Function(int round)? during,
    }) async {
      final from = c.calls.length;
      final began = world.now;
      unawaited(c.room.start());
      for (var n = 1; n <= 5; n++) {
        await world.until(
          () =>
              phaseIs<PlayingPhase>(c) &&
              (c.active.phase as PlayingPhase).roundNumber == n,
        );
        await world.run(sec(20));
        during?.call(n);
        c.room.setPin(_pin);
        c.room.submitGuess();
        if (friendAfter != null) {
          await world.run(friendAfter - sec(20));
          server.guess('friend');
        }
        await world.until(() => phaseIs<ResultPhase>(c));
        expect((c.active.phase as ResultPhase).roundNumber, n);
      }
      await world.until(() => phaseIs<FinishedPhase>(c));
      expect(server.stored.where((s) => s.$1 == 'owner'), hasLength(5));
      return (c.calls.length - from, (world.now - began).inSeconds / 60);
    }

    void report(String what, (int, double) r) {
      // ignore: avoid_print
      print(
        'A13.7: $what: ${r.$1} requests per person '
        '(${r.$2.toStringAsFixed(1)} min)',
      );
    }

    test('requests with and without the bell', () async {
      final results = <String, (int, double)>{};
      for (final full in [true, false]) {
        for (final on in [true, false]) {
          world = RoomWorld();
          server = world.server
            ..enter('friend')
            ..bellOn = on;
          final c = world.open('owner', realBell: true);
          await world.until(() => c.state is RoomActive);
          await world.run(sec(4));
          final name =
              '${on ? 'bell' : 'no bell'}, '
              '${full ? 'rounds run out' : 'everybody guesses'}';
          final r = await play(c, friendAfter: full ? null : sec(30));
          report(name, r);
          results[name] = r;
          c.close();
          expect(c.channels.alive, isEmpty);
          world.clients.clear();
        }
      }
      expect(
        results['no bell, rounds run out']!.$1,
        inInclusiveRange(190, 240),
      );
      expect(results['bell, everybody guesses']!.$1, lessThan(80));
    });

    test('the whole 60 s are used, and everybody guesses', () async {
      for (final on in [true, false]) {
        world = RoomWorld();
        server = world.server
          ..enter('friend')
          ..bellOn = on;
        final c = world.open('owner', realBell: true);
        await world.until(() => c.state is RoomActive);
        await world.run(sec(4));
        final r = await play(c, friendAfter: sec(60));
        report('${on ? 'bell' : 'no bell'}, 60 s a round', r);
        if (on) expect(r.$1, lessThan(95));
        c.close();
        world.clients.clear();
      }
    });

    test('ten players, everybody guesses at another moment', () async {
      for (final on in [true, false]) {
        world = RoomWorld();
        server = world.server
          ..enter('friend')
          ..bellOn = on;
        for (var i = 0; i < 8; i++) {
          server.enter('p$i');
        }
        final c = world.open('owner', realBell: true);
        await world.until(() => c.state is RoomActive);
        await world.run(sec(4));
        final r = await play(
          c,
          friendAfter: sec(50),
          during: (_) {
            for (var i = 0; i < 8; i++) {
              world.after(sec(3 * i + 1.5), () => server.guess('p$i'));
            }
          },
        );
        report('${on ? 'bell' : 'no bell'}, 10 players', r);
        if (on) expect(r.$1, lessThan(130));
        c.close();
        world.clients.clear();
      }
    });

    test('the bell breaks in round 2 and is back in round 4', () async {
      final c = await enter();
      await play(
        c,
        during: (n) {
          if (n == 2) c.channels.down = true;
          if (n == 4) c.channels.down = false;
        },
      );
      expect(c.channels.alive.single.joined, isTrue);
    });

    test('switched off in round 3, and never back', () async {
      final c = await enter();
      await play(
        c,
        during: (n) {
          if (n == 3) server.bellOn = false;
        },
      );
      expect(c.channels.alive, isEmpty);
    });

    test('deaf from the start', () async {
      final c = await enter();
      c.channels.deaf = true;
      await play(c);
    });
  });
}
