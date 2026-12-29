import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/game_models.dart';
import 'package:histoguessr/core/api/models/guess_models.dart';
import 'package:histoguessr/core/auth/auth_gateway.dart';
import 'package:histoguessr/core/map/geo_point.dart';
import 'package:histoguessr/features/room/room_bell.dart';
import 'package:histoguessr/features/room/room_state.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../helpers/fake_auth_gateway.dart';
import '../../helpers/fake_room_server.dart';
import '../../helpers/room_fixtures.dart';

const _pin = GeoPoint(41, 29);
const _state = 'get_room_state';
const _submit = 'submit_room_guess';
const _join = 'join_room';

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
    }
    expect(world.ticking, 0, reason: 'a timer survived the page');
  });

  Future<RoomClient> enter([String user = 'owner']) async {
    final c = world.open(user);
    await world.until(() => c.state is RoomActive);
    return c;
  }

  bool phaseIs<T extends RoomPhase>(RoomClient c) => switch (c.state) {
    RoomActive(:final phase) => phase is T,
    _ => false,
  };

  Future<RoomClient> playing([String user = 'owner']) async {
    final c = await enter(user);
    server.start();
    await world.until(() => phaseIs<PlayingPhase>(c));
    return c;
  }

  PlayingPhase round(RoomClient c) => c.active.phase as PlayingPhase;

  /// Runs until [before] the deadline of the open round (server time).
  Future<void> beforeDeadline(RoomClient c, Duration before) => world.run(
    round(c).deadlineAt.difference(RoomWorld.serverStart.add(world.now)) -
        before,
  );

  Iterable<int> gaps(RoomClient c, String function, Duration from) {
    final times = [
      for (final (f, at) in c.calls)
        if (f == function && at >= from) at,
    ];
    return [
      for (var i = 1; i < times.length; i++)
        (times[i] - times[i - 1]).inMilliseconds,
    ];
  }

  group('lobby', () {
    test('enters by code and shows who is here', () async {
      final c = world.open('owner');
      expect(c.state, const RoomConnecting());
      await world.until(() => c.state is RoomActive);
      final a = c.active;
      expect((a.code, a.mySeat, a.isOwner), ('ABC234', 1, true));
      expect(a.phase, const LobbyPhase());
      expect([for (final p in a.players) p.name], ['owner', 'friend']);
      expect([for (final p in a.players) p.isMe], [true, false]);
      expect([for (final p in a.players) p.isOwner], [true, false]);
      expect((a.secondsLeft, a.draft, a.canSkip), (null, null, false));
      // The friend is gone for 25 s: "connected" comes with "unchanged".
      final version = server.version;
      await world.run(sec(30));
      expect([for (final p in c.active.players) p.connected], [true, false]);
      expect(server.version, version);
    });

    test('asks every 2 s, one request at a time', () async {
      final c = await enter();
      final from = world.now;
      await world.run(sec(60));
      expect(c.count(_state), inInclusiveRange(28, 30));
      for (final g in gaps(c, _state, from)) {
        expect(g, inInclusiveRange(1900, 2300));
      }
      // Answers slower than the pace: still never two at once.
      c.down = sec(3);
      await world.run(sec(30));
      expect(c.mostOpen[_state], 1);
    });

    test('actions: ready, settings, identity, kick', () async {
      final c = await enter();
      final reads = c.count(_state);
      unawaited(c.room.setReady(true));
      expect(c.active.busy, RoomAction.ready);
      // One at a time.
      unawaited(c.room.setReady(false));
      await world.run(ms(100));
      expect(c.active.busy, isNull);
      expect(c.active.players.first.ready, isTrue);
      expect(c.count('set_room_ready'), 1);
      // Its answer is the state: no extra read.
      expect(c.count(_state), reads);

      unawaited(
        c.room.updateSettings(
          const RoomSettings(
            filters: FreeGameFilters(regionId: 'turkey'),
            roundTimeLimitSeconds: 30,
          ),
        ),
      );
      await world.run(ms(100));
      expect(c.active.settings.filters.regionId, 'turkey');
      expect(c.active.settings.roundTimeLimitSeconds, 30);
      unawaited(c.room.setIdentity(displayName: 'Ada', avatarId: 3));
      await world.run(ms(100));
      expect(c.active.actionError, isNull);

      final friend = c.active.players.last;
      unawaited(c.room.kick(seat: friend.seat, joinNo: friend.joinNo + 1));
      await world.run(ms(100));
      expect(c.active.actionError, isA<PlayerNotFound>());
      c.room.clearError();
      expect(c.active.actionError, isNull);
      unawaited(c.room.kick(seat: friend.seat, joinNo: friend.joinNo));
      await world.run(ms(100));
      expect(c.active.players, hasLength(1));
      // Alone: the refusal comes back as an error, and the state is read.
      final before = c.count(_state);
      unawaited(c.room.start());
      await world.run(ms(200));
      expect(c.active.actionError, isA<NotEnoughPlayers>());
      expect(c.count(_state), before + 1);
    });

    test('an action whose answer is lost ends after 10 s', () async {
      final c = await enter();
      c.loseReply.add('set_room_ready');
      unawaited(c.room.setReady(true));
      await world.run(sec(5));
      // The state already shows it, the action is still open.
      expect(c.active.players.first.ready, isTrue);
      expect(c.active.busy, RoomAction.ready);
      await world.run(sec(6));
      expect(c.active.busy, isNull);
      expect(c.active.actionError, isA<NetworkError>());
    });
  });

  group('getting in', () {
    test('every refusal', () async {
      Future<RoomRefused> refused(Map<String, dynamic> answer) async {
        server.joinAnswers.add(answer);
        final c = world.open('visitor');
        await world.run(sec(1));
        return c.state as RoomRefused;
      }

      expect(
        await refused({'status': 'not_found'}),
        const RoomRefused(RoomRefusal.notFound),
      );
      expect(
        await refused({'status': 'full'}),
        const RoomRefused(RoomRefusal.full),
      );
      expect(
        await refused({'status': 'kicked'}),
        const RoomRefused(RoomRefusal.kicked),
      );
      expect(
        await refused({
          'status': 'in_other_room',
          'code': 'XYZ789',
          'phase': 'playing',
        }),
        const RoomRefused(
          RoomRefusal.inOtherRoom,
          otherCode: 'XYZ789',
          otherPhase: RoomPhaseName.playing,
        ),
      );
      // Nobody asks again by itself.
      await world.run(sec(60));
      expect(world.clients.map((c) => c.count(_join)), [1, 1, 1, 1]);
    });

    test('too many codes: the wait counts down, then retry works', () async {
      server.joinAnswers.add({
        'status': 'too_many_attempts',
        'retry_after_seconds': 90,
      });
      final c = world.open('visitor');
      await world.run(sec(1));
      expect((c.state as RoomRefused).reason, RoomRefusal.tooManyAttempts);
      expect((c.state as RoomRefused).retryIn, inInclusiveRange(89, 90));
      await world.run(sec(30));
      expect((c.state as RoomRefused).retryIn, inInclusiveRange(59, 60));
      await world.run(sec(62));
      expect((c.state as RoomRefused).retryIn, isNull);
      expect(c.count(_join), 1);
      c.room.retry();
      await world.run(sec(1));
      expect(c.state, isA<RoomActive>());
    });

    test('leaving the other room on request', () async {
      server.joinAnswers.add({
        'status': 'in_other_room',
        'code': 'XYZ789',
        'phase': 'lobby',
      });
      final c = world.open('visitor');
      await world.run(sec(1));
      expect(server.lastParams[_join]!['p_leave_current'], isFalse);
      c.room.joinLeavingOther();
      await world.run(sec(1));
      expect(server.lastParams[_join]!['p_leave_current'], isTrue);
      expect(c.state, isA<RoomActive>());
    });

    test('waits for the running game and enters by itself', () async {
      final owner = await playing();
      final v = world.open('visitor');
      await world.run(sec(1));
      expect(v.state, const RoomWaiting());
      final from = world.now;
      await world.run(sec(60));
      expect(v.state, const RoomWaiting());
      for (final g in gaps(v, _join, from)) {
        expect(g, inInclusiveRange(5000, 5500));
      }
      expect(v.count(_state), 0);
      expect(leaves(v.history), everyElement(isA<bool>()));
      server.reopen();
      await world.run(sec(6));
      expect(phaseIs<LobbyPhase>(v), isTrue);
      expect(v.active.players.last.isMe, isTrue);
      await world.run(sec(2));
      expect(owner.active.players, hasLength(3));
    });

    test('waiting: full or closed in the meantime', () async {
      await playing();
      final a = world.open('visitor');
      await world.run(sec(1));
      server.joinAnswers.add({'status': 'full'});
      await world.run(sec(6));
      expect(a.state, const RoomRefused(RoomRefusal.full, wasWaiting: true));
      final b = world.open('visitor2');
      await world.run(sec(1));
      server.close();
      await world.run(sec(6));
      expect(
        b.state,
        const RoomRefused(RoomRefusal.notFound, wasWaiting: true),
      );
    });

    test('a broken session fails, retry signs in again', () async {
      final auth = FakeAuthGateway(userId: null);
      auth.failures['signInAnonymously'] = const AuthFailure('down');
      final c = world.open('owner', auth: auth);
      await world.run(sec(1));
      expect((c.state as RoomFailed).error, isA<NotAuthenticated>());
      expect(c.calls, isEmpty);
      auth.failures.clear();
      c.room.retry();
      await world.run(sec(1));
      expect(c.state, isA<RoomActive>());
    });

    test('a missing server function fails instead of trying forever', () async {
      server.errors[_join] = const sb.PostgrestException(
        message: 'function does not exist',
        code: '42883',
      );
      final c = world.open('owner');
      await world.run(sec(20));
      expect((c.state as RoomFailed).error, isA<UnknownGameError>());
      expect(c.count(_join), 3);
    });
  });

  group('a whole game', () {
    test('five rounds, no jump back, and the number of requests', () async {
      final c = await enter();
      final started = world.now;
      final from = c.calls.length;
      unawaited(c.room.start());
      await world.until(() => phaseIs<CountdownPhase>(c));
      expect(c.active.secondsLeft, 3);
      final late = <int>[];
      for (var n = 1; n <= 5; n++) {
        await world.until(
          () => phaseIs<PlayingPhase>(c) && round(c).roundNumber == n,
        );
        late.add(
          RoomWorld.serverStart
              .add(world.now)
              .difference(round(c).startedAt)
              .inMilliseconds,
        );
        // Fresh in every round.
        expect(
          c.active.draft,
          const RoomDraft(year: 1900, pin: null, guess: NotSent()),
        );
        expect(c.active.secondsLeft, 60);
        await world.run(sec(2));
        expect(c.active.secondsLeft, 60, reason: 'the photo is loading');
        c.room.setYear(1950 + n);
        c.room.setPin(_pin);
        await world.run(sec(20));
        server.seen('friend');
        c.room.submitGuess();
        expect(c.active.draft!.guess, isA<Sending>());
        c.room.setYear(1); // locked
        await world.run(ms(100));
        expect(c.active.draft!.guess, isA<Sent>());
        expect(c.active.draft!.year, 1950 + n);
        // The friend never answers: the round runs to its end.
        await world.until(() => phaseIs<ResultPhase>(c));
        final r = c.active.phase as ResultPhase;
        expect(r.roundNumber, n);
        expect(r.results.first.guess!.year, 1950 + n);
        expect(c.active.draft, isNull);
        expect(c.active.canSkip, isFalse);
        await world.run(sec(6));
        expect(c.active.canSkip, isTrue);
      }
      await world.until(() => phaseIs<FinishedPhase>(c));
      // The next round shows up within the tick, the trip and the settling.
      expect(late, everyElement(lessThan(500)));
      final f = c.active.phase as FinishedPhase;
      expect(f.rounds, hasLength(5));
      expect(c.active.secondsLeft, inInclusiveRange(898, 900));
      expect(server.stored.where((s) => s.$1 == 'owner'), hasLength(5));

      // Shown seconds: whole, never up inside a phase, no gaps.
      int? last;
      Type? phase;
      int? number;
      for (final s in c.history.whereType<RoomActive>()) {
        final n = switch (s.phase) {
          PlayingPhase(:final roundNumber) ||
          ResultPhase(:final roundNumber) => roundNumber,
          _ => null,
        };
        if (s.phase.runtimeType == phase && n == number && last != null) {
          expect(s.secondsLeft, inInclusiveRange(last - 1, last));
        }
        (last, phase, number) = (s.secondsLeft, s.phase.runtimeType, n);
      }

      final minutes = (world.now - started).inSeconds / 60;
      final requests = c.calls.length - from;
      printOnFailure('$requests requests in $minutes minutes');
      expect(minutes, inInclusiveRange(6, 7));
      expect(requests, inInclusiveRange(190, 240));
      // ignore: avoid_print
      print(
        'A13.4: $requests requests per person in a full 60 s x 5 game '
        '(${minutes.toStringAsFixed(1)} min)',
      );
    });

    test('with a bell the same game needs far fewer requests', () async {
      final c = await enter();
      c.bell.events.add(RoomBellEvent.up);
      final from = c.calls.length;
      server.start();
      c.bell.events.add(RoomBellEvent.ring);
      await world.until(
        () => phaseIs<FinishedPhase>(c),
        max: const Duration(minutes: 10),
      );
      final requests = c.calls.length - from;
      expect(requests, lessThan(100));
      // ignore: avoid_print
      print('A13.4: $requests requests with a bell');
    });

    test('skip result, play again', () async {
      final c = await playing();
      c.room.setPin(_pin);
      c.room.submitGuess();
      server.guess('friend');
      await world.until(() => phaseIs<ResultPhase>(c));
      unawaited(c.room.skipResult());
      await world.run(ms(100));
      expect(c.active.actionError, isA<TooEarly>());
      await world.until(() => c.active.canSkip);
      unawaited(c.room.skipResult());
      await world.run(ms(100));
      expect(round(c).roundNumber, 2);
      expect(c.active.actionError, isNull);

      for (var n = 2; n <= 5; n++) {
        await world.until(
          () => phaseIs<PlayingPhase>(c) && round(c).roundNumber == n,
        );
        server.guess('owner');
        server.guess('friend');
      }
      await world.until(() => phaseIs<FinishedPhase>(c));
      unawaited(c.room.playAgain());
      await world.run(ms(100));
      expect(phaseIs<LobbyPhase>(c), isTrue);
      expect(c.active.secondsLeft, isNull);
      server.seen('friend');
      unawaited(c.room.start());
      await world.until(() => phaseIs<PlayingPhase>(c));
      // Round 1 again, but of the second game: nothing is left of the first.
      expect((round(c).gameNo, round(c).roundNumber), (2, 1));
      expect(c.active.draft!.guess, const NotSent());
      expect(c.active.draft!.pin, isNull);
    });

    test('ownership moves', () async {
      final c = await enter('friend');
      expect(c.active.isOwner, isFalse);
      server.leave('owner');
      await world.run(sec(3));
      expect(c.active.isOwner, isTrue);
      expect(c.active.players.single.isOwner, isTrue);
      server.ownerSeat = null;
      server.version++;
      await world.run(sec(3));
      expect((c.active.ownerSeat, c.active.isOwner), (null, false));
    });
  });

  group('the guess', () {
    test('goes out by itself at the deadline, inside the tolerance', () async {
      final c = await playing();
      c.room.setYear(1944);
      c.room.setPin(_pin);
      await beforeDeadline(c, ms(200));
      expect(c.count(_submit), 0);
      await world.run(sec(1));
      expect(c.count(_submit), 1);
      expect(server.stored, [('owner', 1, 1944)]);
      expect(c.active.draft!.guess, isA<Sent>());
      final late =
          c.calls.firstWhere((x) => x.$1 == _submit).$2 -
          round(c).deadlineAt.difference(RoomWorld.serverStart);
      expect(late, lessThanOrEqualTo(ms(300)));
      await world.run(sec(2));
      expect(phaseIs<ResultPhase>(c), isTrue);
    });

    test('last second by hand: a lost request is repeated in time', () async {
      final c = await playing();
      c.room.setPin(_pin);
      await beforeDeadline(c, ms(400));
      c.swallow.add(_submit);
      c.room.submitGuess();
      await world.run(ms(600));
      c.swallow.clear();
      expect(server.stored, isEmpty);
      await world.run(ms(700));
      expect(server.stored, [('owner', 1, 1900)]);
      expect(c.active.draft!.guess, isA<Sent>());
    });

    test('the answer is lost: the same guess again counts as sent', () async {
      final c = await playing();
      c.room.setYear(1888);
      c.room.setPin(_pin);
      c.loseReply.add(_submit);
      // The reads do not help: they are lost as well.
      c.loseReply.add(_state);
      c.room.submitGuess();
      await world.run(sec(1));
      expect(server.stored, [('owner', 1, 1888)]);
      expect(c.active.draft!.guess, isA<Sending>());
      c.loseReply.remove(_submit);
      await world.run(ms(2500));
      expect(c.count(_submit), 2);
      final sent = c.active.draft!.guess as Sent;
      expect((sent.guess.year, sent.guess.point), (1888, _pin));
      expect(server.stored, hasLength(1));
      expect(c.active.actionError, isNull);
    });

    test('offline: repeated after 0.5, 1, 2, 2 s until it works', () async {
      final c = await playing();
      c.room.setPin(_pin);
      c.offline = true;
      final from = world.now;
      c.room.submitGuess();
      await world.run(sec(6));
      final g = gaps(c, _submit, from).toList();
      expect(g[0], inInclusiveRange(500, 800));
      expect(g[1], inInclusiveRange(1000, 1300));
      expect(g[2], inInclusiveRange(2000, 2300));
      expect((c.active.draft!.guess as Sending).retrying, isTrue);
      c.offline = false;
      await world.run(ms(2500));
      expect(c.active.draft!.guess, isA<Sent>());
    });

    test('a hanging read does not hold up the guess', () async {
      final c = await playing();
      c.room.setPin(_pin);
      c.swallow.add(_state);
      await beforeDeadline(c, ms(500));
      await world.run(sec(1));
      expect(server.stored, [('owner', 1, 1900)]);
    });

    test('no pin: the empty notice ends the round without waiting', () async {
      final c = await playing();
      c.room.setYear(1700);
      server.guess('friend');
      final deadline = round(c).deadlineAt;
      await beforeDeadline(c, Duration.zero);
      await world.run(ms(250));
      expect(c.count(_submit), 0);
      await world.until(() => phaseIs<ResultPhase>(c));
      final now = RoomWorld.serverStart.add(world.now);
      expect(now.difference(deadline), lessThan(sec(1)));
      expect(server.stored.last, ('owner', 1, null));
      expect(
        c.history.whereType<RoomActive>().any((s) => s.draft?.guess is TimeUp),
        isTrue,
      );
    });

    test('the empty notice too early: once more, then quiet', () async {
      final c = await playing();
      server.errors[_submit] = const sb.PostgrestException(
        message: 'guess_incomplete',
        code: '22023',
      );
      await beforeDeadline(c, Duration.zero);
      await world.run(ms(1900));
      expect(c.count(_submit), 2);
      expect(c.active.draft!.guess, const TimeUp());
      expect(c.active.actionError, isNull);
      await world.run(sec(1));
      expect(phaseIs<ResultPhase>(c), isTrue);
    });

    test('two tabs: the one with the pin wins', () async {
      final a = await playing();
      final b = world.open('owner');
      await world.until(() => phaseIs<PlayingPhase>(b));
      b.room.setYear(1930);
      b.room.setPin(_pin);
      await beforeDeadline(a, Duration.zero);
      await world.run(ms(900));
      expect(server.stored, [('owner', 1, 1930)]);
      for (final c in [a, b]) {
        expect((c.active.draft!.guess as Sent).guess.year, 1930);
      }
    });

    test('a refused place unlocks the guess', () async {
      final c = await playing();
      server.errors[_submit] = const sb.PostgrestException(
        message: 'invalid_latitude',
        code: '22023',
      );
      c.room.setPin(_pin);
      c.room.submitGuess();
      await world.run(ms(200));
      expect(c.active.draft!.guess, const NotSent());
      expect(c.active.actionError, isA<InvalidLatitude>());
      server.errors.clear();
      c.room.submitGuess();
      await world.run(ms(200));
      expect(c.active.draft!.guess, isA<Sent>());
    });

    test('nothing to send without a pin or outside a round', () async {
      final c = await enter();
      c.room.setPin(_pin);
      c.room.submitGuess();
      server.start();
      await world.until(() => phaseIs<PlayingPhase>(c));
      expect(c.active.draft!.pin, isNull);
      expect(c.active.draft!.canSubmit, isFalse);
      c.room.submitGuess();
      await world.run(sec(1));
      expect(c.count(_submit), 0);
    });

    test('a repeat never reaches the next round', () async {
      final c = await playing();
      c.room.setPin(_pin);
      c.swallow.add(_submit);
      c.room.submitGuess();
      await world.run(sec(1));
      server.guess('friend');
      server.guess('owner', year: 1999); // the other tab
      await world.until(() => phaseIs<ResultPhase>(c));
      final n = c.count(_submit);
      c.swallow.clear();
      await world.until(() => phaseIs<PlayingPhase>(c));
      await world.run(sec(10));
      expect(c.count(_submit), n);
      expect(c.active.draft!.guess, const NotSent());
    });
  });

  group('the connection', () {
    test('back-off, reconnecting, and into the right phase', () async {
      final c = await playing();
      await world.run(sec(1));
      c.offline = true;
      await world.run(sec(3));
      expect(c.active.link, RoomLink.reconnecting);
      expect(c.active.phase, isA<PlayingPhase>());
      final from = world.now;
      await world.run(sec(60));
      final g = gaps(c, _state, from).toList();
      expect(g.last, inInclusiveRange(8000, 8400));
      expect(g.length, lessThan(9));
      // Meanwhile the room went on to the result of round 1.
      server.guess('friend');
      c.offline = false;
      await world.run(sec(9));
      expect(c.active.link, RoomLink.online);
      expect(c.active.phase, isA<ResultPhase>());
    });

    test('one failed read is not worth a warning', () async {
      final c = await enter();
      c.offline = true;
      await world.until(() => c.count(_state) == 1);
      await world.run(ms(100));
      c.offline = false;
      await world.run(sec(3));
      expect(c.history.whereType<RoomActive>().map((s) => s.link).toSet(), {
        RoomLink.online,
      });
    });

    test('offline from the start: keeps trying to get in', () async {
      final c = world.open('owner')..offline = true;
      await world.run(sec(5));
      expect(c.state, const RoomConnecting(reconnecting: true));
      c.offline = false;
      await world.run(sec(5));
      expect(c.state, isA<RoomActive>());
    });

    test('an answer that never comes is given up after 6 s', () async {
      final c = await enter();
      c.swallow.add(_state);
      await world.run(sec(3));
      final n = c.count(_state);
      await world.run(sec(3));
      expect(c.count(_state), n);
      c.swallow.clear();
      await world.run(sec(5));
      expect(c.count(_state), greaterThan(n));
      expect(c.active.link, RoomLink.online);
    });

    test('an old answer that comes late changes nothing', () async {
      final c = await enter();
      server.version++; // the next read brings a full lobby state
      c.slowReply[_state] = sec(9);
      await world.run(sec(3));
      server.start();
      await world.until(() => phaseIs<PlayingPhase>(c));
      final from = c.history.length;
      await world.run(sec(8));
      expect(
        c.history.skip(from).whereType<RoomActive>().map((s) => s.phase.name),
        everyElement(RoomPhaseName.playing),
      );
    });

    for (final full in [false, true]) {
      test('a late ${full ? 'state' : '"unchanged"'} of the same version does '
          'not bring back who was here', () async {
        final c = await enter();
        await world.run(sec(22));
        // Asked while the friend still counted as connected, answered later.
        if (full) server.version++;
        c.slowReply[_state] = sec(9);
        await world.run(sec(15));
        expect(c.slowReply, isEmpty);
        final here = [
          for (final s in c.history.whereType<RoomActive>())
            s.players.last.connected,
        ];
        expect(here.last, isFalse);
        expect(here.skip(here.indexOf(false)), everyElement(isFalse));
        expect(c.active.link, RoomLink.online);
      });
    }

    test('the tab comes back: asks at once, whatever it waited for', () async {
      final c = await enter();
      c.offline = true;
      await world.run(sec(40));
      c.offline = false;
      final n = c.count(_state);
      await world.run(ms(300));
      c.wake!();
      expect(c.count(_state), greaterThan(n));
      await world.run(ms(100));
      expect(c.active.link, RoomLink.online);
      // A request from before the sleep hangs: not waited for.
      c.swallow.add(_state);
      await world.run(sec(5));
      c.swallow.clear();
      final m = c.count(_state);
      c.wake!();
      expect(c.count(_state), m + 1);
    });

    test('the computer slept: the clock is right after one answer', () async {
      final c = await playing();
      await world.run(sec(5));
      c.slept = sec(30);
      c.wake!();
      await world.run(ms(100));
      final left = round(c).deadlineAt
          .difference(RoomWorld.serverStart.add(world.now));
      expect(
        c.active.secondsLeft,
        inInclusiveRange(left.inSeconds, left.inSeconds + 1),
      );
    });

    test(
      'offline looks signed out: not the end while the user is the same',
      () async {
        final c = await enter();
        server.errors[_state] = const sb.PostgrestException(
          message: 'not_authenticated',
          code: '42501',
        );
        await world.run(sec(6));
        expect(c.active.link, RoomLink.reconnecting);
        server.errors.clear();
        await world.run(sec(5));
        expect(c.active.link, RoomLink.online);
      },
    );

    test('answers outside the contract: failed after three', () async {
      final c = await enter();
      server.garbled = 2;
      await world.run(sec(10));
      expect(c.state, isA<RoomActive>());
      server.garbled = 3;
      await world.run(sec(10));
      expect((c.state as RoomFailed).error, isA<ParseError>());
      c.room.retry();
      await world.run(sec(1));
      expect(c.state, isA<RoomActive>());
    });

    test('reload in an open round: the sent guess is back', () async {
      final c = await playing();
      c.room.setYear(1815);
      c.room.setPin(_pin);
      c.room.submitGuess();
      await world.run(sec(1));
      c.close();
      world.clients.clear();
      final again = await enter();
      final draft = again.active.draft!;
      expect((draft.year, draft.pin), (1815, _pin));
      expect((draft.guess as Sent).guess.year, 1815);
      await beforeDeadline(again, Duration.zero);
      await world.run(sec(1));
      expect(again.count(_submit), 0);
    });
  });

  group('time', () {
    // The clock provider of every client throws: the device clock (5 minutes
    // off or not) is never read. Slow and lopsided trips are what is left.
    test('slow and lopsided trips: the guess is still in time', () async {
      for (final (up, down) in [(900, 50), (50, 900), (700, 700)]) {
        world = RoomWorld();
        server = world.server..enter('friend');
        final c = world.open('owner')
          ..up = ms(up)
          ..down = ms(down);
        await world.until(() => c.state is RoomActive);
        server.start();
        await world.until(() => phaseIs<PlayingPhase>(c));
        c.room.setPin(_pin);
        await beforeDeadline(c, Duration.zero);
        await world.run(sec(4));
        expect(server.stored, [('owner', 1, 1900)], reason: '$up / $down');
        c.close();
        expect(world.ticking, 0);
      }
    });

    test('a corrected clock does not move the shown seconds up', () async {
      for (var k = 0; k < 8; k++) {
        world = RoomWorld();
        server = world.server..enter('friend');
        // All the time on the way there: the estimate is 450 ms ahead ...
        final c = world.open('owner')
          ..up = ms(900)
          ..down = Duration.zero;
        await world.until(() => c.state is RoomActive);
        server.start();
        await world.until(() => phaseIs<PlayingPhase>(c));
        await world.run(sec(8) + ms(k * 125));
        // ... until a quick answer puts it right.
        c.up = c.down = ms(10);
        final from = c.history.length;
        await world.run(sec(6));
        final shown = [
          for (final s in c.history.skip(from).whereType<RoomActive>())
            s.secondsLeft!,
        ];
        for (var i = 1; i < shown.length; i++) {
          expect(shown[i], lessThanOrEqualTo(shown[i - 1]));
        }
        final left = round(c).deadlineAt
            .difference(RoomWorld.serverStart.add(world.now));
        expect(
          shown.last,
          inInclusiveRange(left.inSeconds, left.inSeconds + 1),
        );
        c.close();
      }
    });

    test('jumpy trips never move the shown seconds up', () async {
      final c = await playing();
      await world.run(sec(5));
      var last = c.active.secondsLeft!;
      for (var i = 0; i < 100; i++) {
        c.up = ms(i * 37 % 900);
        c.down = ms(i * 71 % 900);
        await world.run(ms(500));
        if (!phaseIs<PlayingPhase>(c)) break;
        expect(c.active.secondsLeft, lessThanOrEqualTo(last));
        last = c.active.secondsLeft!;
      }
      expect(last, lessThan(12));
    });
  });

  test('no device clock and no timer of its own in the room code', () {
    final files = Directory('lib/features/room')
        .listSync(recursive: true)
        .whereType<File>()
        .toList();
    expect(files.where((f) => f.path.contains('room_game_view')), isNotEmpty);
    for (final f in files) {
      final code = f.readAsStringSync();
      expect(code, isNot(contains('DateTime.now')), reason: f.path);
      expect(code, isNot(contains('clockProvider')), reason: f.path);
      expect(code, isNot(matches(r'\bTimer\b')), reason: f.path);
      expect(code, isNot(contains('Future.delayed')), reason: f.path);
    }
  });

  group('the bell', () {
    test('ring reads at once, up slows down, down speeds up', () async {
      final c = await enter();
      await world.run(ms(500));
      final n = c.count(_state);
      c.bell.events.add(RoomBellEvent.ring);
      await world.run(ms(10));
      expect(c.count(_state), n + 1);
      // Three rings while reading are one more read.
      for (var i = 0; i < 3; i++) {
        c.bell.events.add(RoomBellEvent.ring);
      }
      await world.run(ms(500));
      expect(c.count(_state), n + 2);
      c.bell.events.add(RoomBellEvent.up);
      await world.run(ms(500));
      final up = c.count(_state);
      await world.run(sec(50));
      expect(c.count(_state) - up, inInclusiveRange(4, 5));
      c.bell.events.add(RoomBellEvent.down);
      await world.run(sec(20));
      expect(c.count(_state) - up, inInclusiveRange(13, 17));
    });
  });

  group('the end', () {
    Future<void> quiet(RoomClient c) async {
      final n = c.calls.length;
      await world.run(sec(60));
      expect(c.calls.length, n);
      expect(world.ticking, 0);
    }

    test('removed by the owner', () async {
      final c = await enter('friend');
      server.leave('friend', 'kicked');
      await world.run(sec(3));
      expect(c.state, const RoomEnded(RoomEnd.kicked));
      await quiet(c);
    });

    test('the room closed', () async {
      final c = await enter();
      server.close();
      await world.run(sec(3));
      expect(c.state, const RoomEnded(RoomEnd.closed));
      await quiet(c);
    });

    test('an action in a closed room tells the real end', () async {
      final c = await enter();
      server.close();
      unawaited(c.room.setReady(true));
      await world.run(ms(300));
      expect(c.state, const RoomEnded(RoomEnd.closed));
    });

    test('left here, left in another tab', () async {
      final a = await enter();
      final b = await enter();
      unawaited(a.room.leave());
      await world.run(ms(200));
      expect(a.state, const RoomEnded(RoomEnd.left));
      await world.run(sec(3));
      expect(b.state, const RoomEnded(RoomEnd.leftElsewhere));
      await quiet(a);
    });

    test('leaving while offline stays in the room with an error', () async {
      final c = await enter();
      c.offline = true;
      unawaited(c.room.leave());
      await world.run(ms(100));
      expect(c.active.actionError, isA<NetworkError>());
      expect(c.active.busy, isNull);
    });

    test('signed out, another account, guest becomes an account', () async {
      final a = await enter();
      a.auth.set(null);
      await world.run(ms(10));
      expect(a.state, const RoomEnded(RoomEnd.signedOut));
      await quiet(a);
      final b = await enter();
      b.auth.set(const AuthSnapshot(userId: 'other', isAnonymous: false));
      await world.run(ms(10));
      expect(b.state, const RoomEnded(RoomEnd.accountChanged));
      final c = await enter();
      c.auth.set(const AuthSnapshot(userId: 'owner', isAnonymous: false));
      await world.run(sec(3));
      expect(c.state, isA<RoomActive>());
    });

    test('closing the page stops everything and leaves nobody', () async {
      final c = await playing();
      c.room.setPin(_pin);
      c.swallow.add(_submit);
      c.room.submitGuess();
      c.slowReply[_state] = sec(3);
      await world.run(ms(2200));
      c.close();
      world.clients.clear();
      expect(world.ticking, 0);
      expect(c.wake, isNull);
      final n = c.calls.length;
      await world.run(sec(30));
      expect(c.calls.length, n);
      expect(c.count('leave_room'), 0);
    });
  });

  group('no answer in an open round', () {
    final secrets = [
      FakeRoomServer.secretYear,
      FakeRoomServer.secretPlace,
      FakeRoomServer.secretScore,
      12.3456,
      65.4321,
    ];

    Iterable<Object> found(RoomState s) =>
        leaves(s).where((v) => secrets.contains(v));

    test('whatever the server adds, and after a result', () async {
      server.leaky = true;
      final c = await playing();
      expect(
        '${server.lastAnswer[_state]}',
        contains(FakeRoomServer.secretPlace),
      );
      c.room.setPin(_pin);
      c.room.submitGuess();
      await world.run(sec(3));
      expect(found(c.active), isEmpty);
      server.guess('friend');
      await world.until(() => phaseIs<ResultPhase>(c));
      // The same walk does find it once the round is closed.
      expect(found(c.active).toSet(), secrets.toSet());
      await world.until(() => phaseIs<PlayingPhase>(c));
      await world.run(sec(3));
      // Totals of earlier rounds are public (round 1 = one round score).
      expect(round(c).standings.first.totalScore, FakeRoomServer.secretScore);
      for (final s in c.history.whereType<RoomActive>()) {
        final phase = s.phase;
        if (phase is! PlayingPhase) continue;
        final totals = phase.standings
            .where((x) => secrets.contains(x.totalScore))
            .length;
        expect(found(s), hasLength(totals), reason: '$s');
      }
    });
  });

  test('GuessEcho of a sending guess is what was chosen', () async {
    final c = await playing();
    c.room.setYear(-499);
    c.room.setPin(_pin);
    c.room.submitGuess();
    expect(
      c.active.draft!.guess,
      const Sending(GuessEcho(year: -499, point: _pin)),
    );
  });
}
