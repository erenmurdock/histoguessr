import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/app/app_router.dart';
import 'package:histoguessr/core/map/geo_point.dart';
import 'package:histoguessr/features/room/game/room_game_view.dart';
import 'package:histoguessr/features/room/room_state.dart';

import '../../helpers/fake_room_server.dart';
import 'room_game_people.dart';
import 'room_test_env.dart';

const desktop = Size(1536, 730);
const phone = Size(390, 844);

/// A game played through the real page, controller and API on the fake server.
class Play {
  Play(this.tester, this.env, this.all);

  final WidgetTester tester;
  final RoomEnv env;
  final List<String> all;

  List<String> get rest => [
    for (final id in all)
      if (id != env.user) id,
  ];
  RoomActive get room => env.client.active;

  Future<void> until<P extends RoomPhase>({int? round}) async {
    for (var i = 0; i < 400; i++) {
      final state = env.client.state;
      if (state is RoomActive && state.phase is P) {
        final at = switch (state.phase) {
          PlayingPhase(:final roundNumber) ||
          ResultPhase(:final roundNumber) => roundNumber,
          _ => null,
        };
        if (round == null || at == round) {
          await tester.pump(const Duration(milliseconds: 60));
          return;
        }
      }
      await env.world.run(ms(250));
      // As the pages of the others keep asking.
      for (final id in rest) {
        if (connected.contains(id)) env.server.seen(id);
      }
      await tester.pump();
    }
    fail('no $P (round $round); state ${env.client.state}');
  }

  late final Set<String> connected = {...rest};

  void othersGuess() => env.guesses([
    for (final id in rest)
      if (connected.contains(id)) id,
  ], all);

  Future<void> pin() async {
    final place = find.text('Nerede?');
    if (env.map.controller == null || key('phone-place').evaluate().isEmpty) {
      if (key('room-side').evaluate().isEmpty) await env.tap(tester, place);
    }
    await tester.tap(key('fake-map'));
    await tester.pump();
  }

  Future<void> submit() async {
    await tester.tap(key('room-submit'));
    await env.run(tester, sec(1));
  }
}

Future<Play> start(
  WidgetTester tester, {
  int people = 3,
  String user = 'owner',
  Size size = desktop,
  Locale locale = const Locale('tr'),
}) async {
  final env = RoomEnv(user: user, locale: locale);
  final all = env.seatPeople(people);
  await env.open(tester, size: size);
  if (user == 'owner') {
    await env.tap(tester, key('room-start'));
  } else {
    env.server.start();
  }
  final play = Play(tester, env, all);
  await play.until<CountdownPhase>();
  return play;
}

void main() {
  for (final (people, user, size) in [
    (2, 'owner', desktop),
    (3, 'me', desktop),
    (10, 'owner', phone),
    (2, 'me', phone),
  ]) {
    final onPhone = size == phone;
    testWidgets('a whole game: $people people, $user, '
        '${onPhone ? 'phone' : 'desktop'}', (tester) async {
      final p = await start(tester, people: people, user: user, size: size);
      final env = p.env;
      expect(find.text('Hazır ol!'), findsOneWidget);
      expect(key('fake-map'), findsNothing);

      for (var round = 1; round <= 5; round++) {
        await p.until<PlayingPhase>(round: round);
        // Everything starts anew.
        expect(p.room.draft!.year, 1900);
        expect(env.map.lastConfig!.overlay.guess, isNull);
        expect(env.map.lastConfig!.overlay.correct, isNull);
        expect(env.map.lastConfig!.overlay.players, isEmpty);
        if (round > 1) {
          await env.run(tester);
          expect(env.map.cameraResets, round - 1);
        }
        expect(
          find.text('0 / $people'),
          onPhone ? findsNothing : findsOneWidget,
        );

        if (onPhone) expect(find.text('+10'), findsOneWidget);
        await tester.tap(find.text('+10'));
        await tester.pump();
        expect(p.room.draft!.year, 1910);
        await p.pin();
        await p.submit();
        expect(env.server.stored.last, (user, round, 1910));
        expect(find.text('Tahminin gönderildi'), findsOneWidget);
        expect(key('room-submit'), findsNothing);
        if (!onPhone) {
          // My pin stays and a tap does not move it.
          env.map.tapPoint = const GeoPoint(1, 1);
          await tester.tap(key('fake-map'));
          await tester.pump();
          expect(
            env.map.lastConfig!.overlay.guess,
            const GeoPoint(41.05, 29.01),
          );
          env.map.tapPoint = const GeoPoint(41.05, 29.01);
        }

        p.othersGuess();
        await p.until<ResultPhase>(round: round);
        expect(env.map.lastConfig!.overlay.players, hasLength(people));
        expect(env.map.lastConfig!.overlay.correct, isNotNull);
        expect(env.map.lastConfig!.tapEnabled, isFalse);
        expect(find.text('Berlin Duvarı ·\u00A01989'), findsOneWidget);
        expect(find.text(round == 5 ? 'Bitiş' : 'Sıradaki'), findsOneWidget);
        if (user == 'owner') {
          await tester.tap(key('room-skip'), warnIfMissed: false);
          await env.run(tester);
          expect(env.client.count('skip_room_result'), round - 1);
          while (!p.room.canSkip) {
            await env.run(tester);
          }
          await env.tap(tester, key('room-skip'));
          expect(env.client.count('skip_room_result'), round);
        } else {
          expect(key('room-skip'), findsNothing);
        }
      }

      await p.until<FinishedPhase>();
      // One map for all five rounds.
      expect(env.map.instances, 1);
      expect(key('fake-map'), findsNothing);
      expect(find.byKey(const ValueKey('room-winner')), findsOneWidget);

      if (user == 'owner') {
        await env.tap(tester, key('room-again'));
      } else {
        expect(key('room-again'), findsNothing);
        expect(find.textContaining('lobiye döneceksin'), findsOneWidget);
        env.server.reopen();
      }
      await p.until<LobbyPhase>();
      expect(find.byType(RoomGameView), findsNothing);

      // The second game.
      env.server.start();
      await p.until<PlayingPhase>(round: 1);
      expect(env.map.instances, 2);
      expect(env.map.lastConfig!.overlay.guess, isNull);
      expect(tester.takeException(), isNull);

      env.router.go('/');
      await env.run(tester);
      expect(env.world.ticking, 0);
    });
  }

  group('time runs out', () {
    testWidgets('with a pin: it is sent', (tester) async {
      final p = await start(tester);
      await p.until<PlayingPhase>();
      await p.pin();
      await p.until<ResultPhase>();
      expect(p.env.server.stored, contains(('owner', 1, 1900)));
      expect(p.env.map.lastConfig!.overlay.players.single.isMe, isTrue);
    });

    for (final size in [desktop, phone]) {
      testWidgets('without a pin, ${size.width}', (tester) async {
        final p = await start(tester, size: size);
        await p.until<PlayingPhase>();
        while (p.room.secondsLeft! > 10) {
          await p.env.run(tester, sec(1));
          for (final id in p.rest) {
            p.env.server.seen(id);
          }
        }
        // The last seconds are red; there is a clock in every form.
        expect(key(size == phone ? 'room-time' : 'room-clock'), findsOneWidget);
        while (p.room.draft?.guess is! TimeUp) {
          await p.env.run(tester, ms(100));
        }
        await tester.pump();
        expect(find.text('Süre doldu'), findsOneWidget);
        expect(find.text('Bu tur tahmin göndermedin'), findsOneWidget);
        await p.until<ResultPhase>();
        expect(find.text('Bu turda kimse tahmin etmedi'), findsOneWidget);
        final overlay = p.env.map.lastConfig!.overlay;
        expect(overlay.players, isEmpty);
        expect(overlay.correct, const GeoPoint(52.52, 13.4));
        expect(find.textContaining('Tahmin yok'), findsWidgets);
      });
    }
  });

  group('reload', () {
    /// A second page of the same person, as after F5.
    Future<RoomEnv> reload(WidgetTester tester, Play p) async {
      await tester.pumpWidget(const SizedBox());
      final fresh = RoomEnv.again(p.env);
      await fresh.open(tester, size: desktop);
      return fresh;
    }

    testWidgets('every phase comes back', (tester) async {
      final p = await start(tester);
      var env = await reload(tester, p);
      expect(find.text('Hazır ol!'), findsOneWidget);
      await env.run(tester, sec(4));
      expect(key('room-submit'), findsOneWidget);
      env = await reload(tester, p);
      expect(key('room-submit'), findsOneWidget);
      env.server.guess('owner', year: 1234, lat: 1, lng: 2);
      env = await reload(tester, p);
      expect(find.text('Tahminin gönderildi'), findsOneWidget);
      expect(env.map.lastConfig!.overlay.guess, const GeoPoint(1, 2));
      env.guesses(p.rest, p.all);
      env = await reload(tester, p);
      expect(find.text('Sıralama'), findsOneWidget);
      expect(env.map.lastConfig!.overlay.players, hasLength(3));
      for (var i = 0; i < 4; i++) {
        await env.run(tester, sec(11));
        env.guesses(p.all, p.all);
        await env.run(tester, sec(1));
      }
      await env.run(tester, sec(11));
      expect(key('room-winner'), findsOneWidget);
      env = await reload(tester, p);
      expect(key('room-winner'), findsOneWidget);
    });
  });

  group('people', () {
    testWidgets('somebody leaves in a round, somebody loses the connection', (
      tester,
    ) async {
      final p = await start(tester, people: 5);
      await p.until<PlayingPhase>();
      final gone = p.rest[0], lost = p.rest[1];
      p.connected.removeAll([gone, lost]);
      p.env.server.leave(gone);
      await p.env.run(tester, sec(3));
      // Neither drawn nor counted.
      expect(find.text('0 / 4'), findsOneWidget);
      for (var i = 0; i < 9; i++) {
        for (final id in p.connected) {
          p.env.server.seen(id);
        }
        await p.env.run(tester, sec(3));
      }
      await p.pin();
      await p.submit();
      expect(find.text('bağlantı yok'), findsOneWidget);
      expect(find.text('düşünüyor'), findsNWidgets(2));
      p.othersGuess();
      p.env.server.guess(lost);
      await p.until<ResultPhase>();
      expect(find.text('Ayrıldı · Tahmin yok'), findsOneWidget);
    });

    testWidgets('who left keeps the place on the podium', (tester) async {
      final p = await start(tester, people: 3);
      for (var round = 1; round <= 5; round++) {
        await p.until<PlayingPhase>(round: round);
        p.env.guesses([
          for (final id in p.all)
            if (round < 5 || id != p.rest[0]) id,
        ], p.all);
        if (round == 4) {
          p.env.server.leave(p.rest[0]);
          p.connected.remove(p.rest[0]);
        }
        if (round < 5) await p.until<ResultPhase>(round: round);
      }
      await p.until<FinishedPhase>();
      expect(find.text('Ayrıldı'), findsOneWidget);
      expect(key('podium-2'), findsOneWidget);
    });

    testWidgets('the owner leaves: the next one gets the button', (
      tester,
    ) async {
      final p = await start(tester, user: 'me');
      await p.until<PlayingPhase>();
      p.env.guesses(p.all, p.all);
      await p.until<ResultPhase>();
      expect(key('room-skip'), findsNothing);
      p.env.server.leave(p.all[0]);
      await p.env.run(tester, sec(3));
      expect(key('room-skip'), findsOneWidget);
    });

    testWidgets('equal points: two winners, one place', (tester) async {
      final p = await start(tester, people: 2);
      p.env.server.scoring = (_, _) =>
          (year: 4000, place: 3000, yearError: 0, km: 5);
      for (var round = 1; round <= 5; round++) {
        await p.until<PlayingPhase>(round: round);
        p.env.guesses(p.all, p.all);
        await p.until<ResultPhase>(round: round);
        expect(find.text('En yakın: Eren ve Defne, 5 km'), findsOneWidget);
        expect(find.text('Tam isabet, 5 km uzakta'), findsOneWidget);
      }
      await p.until<FinishedPhase>();
      expect(find.text('Kazananlar Eren ve Defne!'), findsOneWidget);
      expect(find.text('1. Eren'), findsOneWidget);
      expect(find.text('1. Defne'), findsOneWidget);
    });

    testWidgets('no answer: scores are still there', (tester) async {
      final p = await start(tester);
      p.env.server.noAnswer = true;
      await p.until<PlayingPhase>();
      p.env.guesses(p.all, p.all);
      await p.until<ResultPhase>();
      expect(find.text('Cevap gösterilemiyor'), findsOneWidget);
      expect(p.env.map.lastConfig!.overlay.correct, isNull);
      expect(p.env.map.lastConfig!.overlay.players, hasLength(3));
      expect(key('room-closest').evaluate(), isEmpty);
      expect(tester.takeException(), isNull);
    });
  });

  group('the connection', () {
    for (final size in [desktop, phone]) {
      testWidgets('lost and back, ${size.width}', (tester) async {
        final p = await start(tester, size: size);
        await p.until<PlayingPhase>();
        p.env.client.offline = true;
        await p.env.run(tester, sec(12));
        expect(key('room-reconnecting'), findsOneWidget);
        // Guessing goes on.
        await p.pin();
        await tester.tap(key('room-submit'));
        await p.env.run(tester, sec(2));
        expect(find.text('Gönderiliyor…'), findsOneWidget);
        p.env.client.offline = false;
        await p.env.run(tester, sec(12));
        expect(key('room-reconnecting'), findsNothing);
        expect(find.text('Tahminin gönderildi'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('leaving', () {
    testWidgets('asks while the game runs', (tester) async {
      final p = await start(tester);
      await p.until<PlayingPhase>();
      await p.env.tap(tester, key('room-game-leave'));
      expect(find.text('Oyundan ayrılmak istiyor musun?'), findsOneWidget);
      // The question stays when the round ends.
      p.env.guesses(p.all, p.all);
      await p.until<ResultPhase>();
      expect(find.text('Oyundan ayrılmak istiyor musun?'), findsOneWidget);
      await p.env.tap(tester, key('confirm-other'));
      expect(p.env.client.count('leave_room'), 0);
      await p.env.tap(tester, key('room-game-leave'));
      await p.env.tap(tester, key('confirm-yes'));
      expect(p.env.client.count('leave_room'), 1);
      expect(p.env.path, AppRoutes.rooms);
      await p.env.run(tester, sec(1));
      expect(p.env.world.ticking, 0);
    });

    testWidgets('does not ask after it', (tester) async {
      final p = await finished(tester);
      await p.env.tap(tester, key('room-leave'));
      expect(p.env.path, AppRoutes.rooms);
    });
  });

  group('after the game', () {
    testWidgets('copy and WhatsApp hold names and totals only', (tester) async {
      final p = await finished(tester);
      await p.env.tap(tester, key('room-copy'));
      final text = p.env.share.copied.single;
      expect(text, startsWith('PastPin · Arkadaşlarla\n1. '));
      expect(text, contains('Eren'));
      expect(text, isNot(contains('Berlin')));
      expect(text, isNot(contains('1989')));
      expect(text, isNot(contains('ABC234')));
      await p.env.tap(tester, key('room-whatsapp'));
      expect(p.env.share.opened.single.host, 'wa.me');
    });

    testWidgets('phone: the share window', (tester) async {
      final p = await finished(tester, size: phone);
      await p.env.tap(tester, key('room-share'));
      await p.env.tap(tester, key('room-copy'));
      expect(p.env.share.copied, hasLength(1));
      expect(key('room-share-window'), findsNothing);
    });

    testWidgets('stories close when the lobby opens', (tester) async {
      final p = await finished(tester, user: 'me');
      await p.env.tap(tester, key('room-stories'));
      expect(key('room-story-5'), findsOneWidget);
      expect(find.text('Hikâye'), findsWidgets);
      p.env.server.reopen();
      await p.until<LobbyPhase>();
      await p.env.run(tester);
      expect(key('room-story-5'), findsNothing);
      expect(find.text('Lobi'), findsOneWidget);
    });
  });

  group('the map', () {
    testWidgets('enlarges in place, Esc shrinks it, a new round too', (
      tester,
    ) async {
      final p = await start(tester);
      await p.until<PlayingPhase>();
      final small = tester.getSize(key('fake-map'));
      await p.env.tap(tester, key('map-enlarge'));
      expect(tester.getSize(key('fake-map')).height, greaterThan(small.height));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(tester.getSize(key('fake-map')), small);
      await p.env.tap(tester, key('map-enlarge'));
      p.env.guesses(p.all, p.all);
      await p.until<PlayingPhase>(round: 2);
      await p.env.run(tester);
      expect(tester.getSize(key('fake-map')), small);
      expect(p.env.map.instances, 1);
    });

    testWidgets('phone: full screen, "done" and the next round', (
      tester,
    ) async {
      final p = await start(tester, size: phone);
      await p.until<PlayingPhase>();
      await p.pin();
      await p.env.tap(tester, key('phone-map-open'));
      expect(tester.getSize(key('fake-map')).height, greaterThan(700));
      await p.env.tap(tester, key('phone-map-done'));
      expect(tester.getSize(key('fake-map')).height, lessThan(400));
      expect(p.env.server.stored, isEmpty);
      p.env.guesses(p.all, p.all);
      await p.until<PlayingPhase>(round: 2);
      await p.env.run(tester);
      // "When?" again.
      expect(find.text('+10'), findsOneWidget);
      expect(p.env.map.instances, 1);
    });
  });
}

Future<Play> finished(
  WidgetTester tester, {
  String user = 'owner',
  Size size = desktop,
}) async {
  final p = await start(tester, user: user, size: size);
  for (var round = 1; round <= 5; round++) {
    await p.until<PlayingPhase>(round: round);
    p.env.guesses(p.all, p.all);
  }
  await p.until<FinishedPhase>();
  return p;
}
