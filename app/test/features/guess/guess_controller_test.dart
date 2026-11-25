import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/game_models.dart';
import 'package:histoguessr/core/api/models/round_models.dart';
import 'package:histoguessr/core/map/geo_point.dart';
import 'package:histoguessr/features/guess/guess_controller.dart';
import 'package:histoguessr/features/guess/guess_providers.dart';
import 'package:histoguessr/features/guess/guess_state.dart';

import '../../helpers/fake_game_api.dart';

const _pin = GeoPoint(39.9, 32.8);

class _Harness {
  _Harness() {
    container = ProviderContainer(
      overrides: guessOverrides(api: api, clock: clock, ticker: ticker),
    );
    container.listen(guessControllerProvider('g1'), (_, _) {});
  }

  _Harness.custom({required TickScheduler scheduler}) {
    container = ProviderContainer(
      overrides: [
        ...guessOverrides(api: api, clock: clock),
        tickSchedulerProvider.overrideWithValue(scheduler),
      ],
    );
    container.listen(guessControllerProvider('g1'), (_, _) {});
  }

  final FakeGameApi api = FakeGameApi();
  final FakeClock clock = FakeClock(t0);
  final FakeTicker ticker = FakeTicker();
  late final ProviderContainer container;

  GuessState get state => container.read(guessControllerProvider('g1'));
  GuessController get controller =>
      container.read(guessControllerProvider('g1').notifier);

  /// Lets microtask-driven futures settle.
  Future<void> settle() async {
    for (var i = 0; i < 8; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  void dispose() => container.dispose();
}

void main() {
  late _Harness h;

  setUp(() => h = _Harness());
  tearDown(() => h.dispose());

  group('opening', () {
    test('new untimed round: playing, defaults, no ticker', () async {
      h.api.startRounds.add(makeStart(makeRound()));
      await h.settle();

      expect(h.state.phase, GuessPhase.playing);
      expect(h.state.year, GuessState.defaultYear);
      expect(h.state.pin, isNull);
      expect(h.state.remaining, isNull);
      expect(h.state.meta!.isDaily, isFalse);
      expect(h.ticker.running, isFalse);
      // A11.1: resume_game first; "no round yet" -> start_round.
      expect(h.api.calls, ['getGameMeta', 'resumeGame', 'startRound']);
    });

    test('resumed round brings its already revealed hints', () async {
      h.api.startRounds.add(
        makeStart(makeRound(hints: [hintCard(2), hintCard(1)])),
      );
      await h.settle();

      expect(h.state.hints.map((x) => x.position), [1, 2]);
      expect(h.state.canRevealHint, isTrue);
    });

    test('finished game (round null) -> finished, ticker stopped', () async {
      h.api.startRounds.add(
        makeStart(null, game: makeGame(total: 31000, played: 5)),
      );
      await h.settle();

      expect(h.state.phase, GuessPhase.finished);
      expect(h.state.game!.totalScore, 31000);
      expect(h.ticker.running, isFalse);
    });

    test('load error -> failed with the mapped error, retry works', () async {
      h.api.startRounds
        ..add(const NetworkError())
        ..add(makeStart(makeRound()));
      await h.settle();
      expect(h.state.phase, GuessPhase.failed);
      expect(h.state.error, isA<NetworkError>());

      await h.controller.load();
      expect(h.state.phase, GuessPhase.playing);
      expect(h.state.error, isNull);
    });

    test('reload after the game ended: finished view with the games-row '
        'total (no error card)', () async {
      h.api.meta = const GameMeta(
        isDaily: false,
        dailyDate: null,
        regionId: null,
        totalScore: 27000,
      );
      h.api.startRounds.add(const GameFinished());
      await h.settle();
      expect(h.state.phase, GuessPhase.finished);
      expect(h.state.error, isNull);
      expect(h.state.game!.totalScore, 27000);
      expect(h.state.game!.status, 'completed');
    });

    test('game_finished without a readable total keeps the error', () async {
      // default fake meta has no total_score
      h.api.startRounds.add(const GameFinished());
      await h.settle();
      expect(h.state.phase, GuessPhase.failed);
      expect(h.state.error, isA<GameFinished>());
    });

    test('missing game row -> failed with GameNotFound', () async {
      h.api.metaError = const GameNotFound();
      await h.settle();
      expect(h.state.phase, GuessPhase.failed);
      expect(h.state.error, isA<GameNotFound>());
    });

    test('daily game meta is exposed (subtitle / no region)', () async {
      h.api.meta = const GameMeta(
        isDaily: true,
        dailyDate: '2026-11-17',
        regionId: null,
      );
      h.api.startRounds.add(makeStart(makeRound(hintsAvailable: 0)));
      await h.settle();
      expect(h.state.meta!.isDaily, isTrue);
      expect(h.state.showHintButton, isFalse);
    });
  });

  group('hints', () {
    test('reveal 1 -> 3 then limit', () async {
      h.api.startRounds.add(makeStart(makeRound()));
      await h.settle();
      for (var n = 1; n <= 3; n++) {
        h.api.reveals.add(
          HintReveal(roundId: 'round-1', hintsRevealed: n, hint: hintCard(n)),
        );
        await h.controller.revealHint();
        expect(h.state.hints.length, n);
      }
      expect(h.state.canRevealHint, isFalse);

      await h.controller.revealHint(); // no extra call
      expect(h.api.calls.where((c) => c == 'revealHint').length, 3);
    });

    test('hint error stays inline, state keeps playing', () async {
      h.api.startRounds.add(makeStart(makeRound()));
      await h.settle();
      h.api.reveals.add(const NoMoreHints());
      await h.controller.revealHint();
      expect(h.state.phase, GuessPhase.playing);
      expect(h.state.actionError, isA<NoMoreHints>());
      expect(h.state.revealingHint, isFalse);
    });

    test('no hint button when hints_available is 0', () async {
      h.api.startRounds.add(makeStart(makeRound(hintsAvailable: 0)));
      await h.settle();
      await h.controller.revealHint();
      expect(h.api.calls, isNot(contains('revealHint')));
    });
  });

  group('submitting', () {
    test('needs a pin; sends year + pin; shows the result', () async {
      h.api.startRounds.add(makeStart(makeRound()));
      await h.settle();

      await h.controller.submit();
      expect(h.api.submits, isEmpty);

      h.controller
        ..setYear(1905)
        ..setPin(_pin);
      h.api.guessResults.add(makeResult());
      await h.controller.submit();

      expect(h.api.submits.single.year, 1905);
      expect(h.api.submits.single.point, _pin);
      expect(h.state.phase, GuessPhase.result);
      expect(h.state.result!.score.roundScore, 7000);
      expect(h.state.game!.totalScore, 7000);
    });

    test('double submit while in flight sends once', () async {
      h.api.startRounds.add(makeStart(makeRound()));
      await h.settle();
      h.controller.setPin(_pin);
      h.api.submitGate = Completer<void>();
      h.api.guessResults.add(makeResult());

      final first = h.controller.submit();
      expect(h.state.phase, GuessPhase.submitting);
      await h.controller.submit(); // ignored
      h.api.submitGate!.complete();
      await first;

      expect(h.api.submits.length, 1);
      expect(h.state.phase, GuessPhase.result);
    });

    test('server error returns to playing with the mapped error', () async {
      h.api.startRounds.add(makeStart(makeRound()));
      await h.settle();
      h.controller.setPin(_pin);
      h.api.guessResults.add(const InvalidYear());
      await h.controller.submit();

      expect(h.state.phase, GuessPhase.playing);
      expect(h.state.actionError, isA<InvalidYear>());
      expect(h.state.pin, _pin); // input kept for another try
    });

    test('next round starts a new round with fresh input', () async {
      h.api.startRounds.add(makeStart(makeRound()));
      await h.settle();
      h.controller
        ..setYear(1500)
        ..setPin(_pin);
      h.api.guessResults.add(makeResult());
      await h.controller.submit();

      h.api.startRounds.add(
        makeStart(
          makeRound(id: 'round-2', number: 2),
          game: makeGame(total: 7000, played: 1),
        ),
      );
      await h.controller.nextRound();

      expect(h.state.phase, GuessPhase.playing);
      expect(h.state.round!.roundNumber, 2);
      expect(h.state.year, GuessState.defaultYear);
      expect(h.state.pin, isNull);
      expect(h.state.hints, isEmpty);
    });

    test('last round: nextRound -> finished', () async {
      h.api.startRounds.add(
        makeStart(
          makeRound(id: 'round-5', number: 5),
          game: makeGame(total: 20000, played: 4),
        ),
      );
      await h.settle();
      h.controller.setPin(_pin);
      h.api.guessResults.add(
        makeResult(
          roundId: 'round-5',
          number: 5,
          game: makeGame(total: 27000, played: 5, status: 'completed'),
        ),
      );
      await h.controller.submit();
      expect(h.state.isLastRound, isTrue);

      // submit_guess already completed the game: no start_round call (the
      // server would answer game_finished).
      await h.controller.nextRound();
      expect(h.state.phase, GuessPhase.finished);
      expect(h.state.actionError, isNull);
      expect(h.state.game!.totalScore, 27000);
      expect(h.api.calls.where((c) => c == 'startRound').length, 1);
    });

    test('game_finished from start_round on "next" is not shown', () async {
      h.api.startRounds.add(
        makeStart(
          makeRound(id: 'round-3', number: 3),
          game: makeGame(total: 8000, played: 2),
        ),
      );
      await h.settle();
      h.controller.setPin(_pin);
      h.api.guessResults.add(makeResult(roundId: 'round-3', number: 3));
      await h.controller.submit();

      h.api.startRounds.add(const GameFinished());
      await h.controller.nextRound();
      expect(h.state.phase, GuessPhase.finished);
      expect(h.state.actionError, isNull);
    });
  });

  group('countdown', () {
    final deadline = t0.add(const Duration(seconds: 90));

    Future<void> openTimed({
      Duration clientSkew = Duration.zero,
      int number = 1,
      String id = 'round-1',
    }) async {
      // The client clock runs `clientSkew` ahead of the server.
      h.clock.now = t0.add(clientSkew);
      h.api.startRounds.add(
        makeStart(
          makeRound(id: id, number: number, deadline: deadline, serverNow: t0),
        ),
      );
      await h.settle();
    }

    test('remaining uses server_now, not the client clock', () async {
      await openTimed(clientSkew: const Duration(hours: 3));
      expect(h.state.remaining, const Duration(seconds: 90));

      h.clock.advance(const Duration(seconds: 30));
      h.ticker.tick();
      expect(h.state.remaining, const Duration(seconds: 60));
      expect(h.ticker.running, isTrue);
    });

    test('offset is recomputed on EVERY start_round (next round)', () async {
      await openTimed(clientSkew: const Duration(hours: 3));
      h.controller.setPin(_pin);
      h.api.guessResults.add(makeResult());
      await h.controller.submit();

      // Next round: the client clock is now 5 minutes behind the server.
      final serverNow = t0.add(const Duration(minutes: 10));
      h.clock.now = serverNow.subtract(const Duration(minutes: 5));
      h.api.startRounds.add(
        makeStart(
          makeRound(
            id: 'round-2',
            number: 2,
            deadline: serverNow.add(const Duration(seconds: 45)),
            serverNow: serverNow,
          ),
        ),
      );
      await h.controller.nextRound();
      expect(h.state.remaining, const Duration(seconds: 45));
    });

    test(
      'with a pin: time up sends current year + pin automatically',
      () async {
        await openTimed();
        h.controller
          ..setYear(1820)
          ..setPin(_pin);
        h.api.guessResults.add(makeResult(timedOut: false));

        h.clock.advance(const Duration(seconds: 91));
        h.ticker.tick();
        await h.settle();

        expect(h.api.submits.single.year, 1820);
        expect(h.api.submits.single.point, _pin);
        expect(h.state.phase, GuessPhase.result);
      },
    );

    test('without a pin: sends the empty time-up notice', () async {
      await openTimed();
      h.api.guessResults.add(makeResult(timedOut: true));

      h.clock.advance(const Duration(seconds: 91));
      h.ticker.tick();
      await h.settle();

      expect(h.api.submits.single.year, isNull);
      expect(h.api.submits.single.point, isNull);
      expect(h.state.phase, GuessPhase.result);
      expect(h.state.result!.timedOut, isTrue);
    });

    test('auto submit happens once even with many ticks', () async {
      await openTimed();
      h.api.submitGate = Completer<void>();
      h.api.guessResults.add(makeResult(timedOut: true));

      h.clock.advance(const Duration(seconds: 91));
      h.ticker.tick();
      h.ticker.tick();
      h.ticker.tick();
      h.api.submitGate!.complete();
      await h.settle();

      expect(h.api.submits.length, 1);
    });

    test('last round: deadline passing after the result sends nothing and '
        'shows no error', () async {
      h.clock.now = t0;
      h.api.startRounds.add(
        makeStart(
          makeRound(
            id: 'round-5',
            number: 5,
            deadline: deadline,
            serverNow: t0,
          ),
          game: makeGame(total: 20000, played: 4),
        ),
      );
      await h.settle();
      h.controller.setPin(_pin);
      h.api.guessResults.add(
        makeResult(
          roundId: 'round-5',
          number: 5,
          game: makeGame(total: 27000, played: 5, status: 'completed'),
        ),
      );
      await h.controller.submit();
      expect(h.state.phase, GuessPhase.result);

      // The clock runs past the deadline; stray ticks must do nothing.
      final callsBefore = h.api.calls.length;
      h.clock.advance(const Duration(minutes: 5));
      h.ticker.tick();
      h.ticker.tick();
      await h.settle();
      await h.controller.submit(auto: true);
      await h.controller.submit();

      expect(h.api.calls.length, callsBefore);
      expect(h.api.submits.length, 1);
      expect(h.state.phase, GuessPhase.result);
      expect(h.state.actionError, isNull);
      expect(h.ticker.running, isFalse);
    });

    for (final last in [true, false]) {
      test(
        '${last ? 'last' : 'middle'} round: manual submit, then a leaked '
        'ticker keeps firing past deadline + grace: nothing is sent',
        () async {
          final number = last ? 5 : 2;
          final id = 'round-$number';
          // A ticker whose cancel does NOT stop callbacks (worst case).
          void Function()? leaked;
          final c = _Harness.custom(
            scheduler: (cb) {
              leaked = cb;
              return () {};
            },
          );
          addTearDown(c.dispose);
          c.api.startRounds.add(
            makeStart(
              makeRound(
                id: id,
                number: number,
                deadline: deadline,
                serverNow: t0,
              ),
              game: makeGame(total: 8000, played: number - 1),
            ),
          );
          await c.settle();
          c.controller.setPin(_pin);
          c.api.guessResults.add(
            makeResult(
              roundId: id,
              number: number,
              game: makeGame(
                total: 15000,
                played: number,
                status: last ? 'completed' : 'in_progress',
              ),
            ),
          );
          await c.controller.submit();
          expect(c.state.phase, GuessPhase.result);
          final calls = c.api.calls.length;

          c.clock.advance(const Duration(minutes: 10)); // deadline + grace gone
          for (var i = 0; i < 20; i++) {
            leaked?.call();
            await c.settle();
          }

          expect(c.api.calls.length, calls);
          expect(c.api.submits.length, 1);
          expect(c.state.phase, GuessPhase.result);
          expect(c.state.actionError, isNull);
        },
      );
    }

    test('closed last round + start_round game_finished -> time-up result, '
        'next finishes, no error', () async {
      await openTimed();
      h.api.guessResults.add(const RoundAlreadyGuessed());
      h.api.startRounds.add(const GameFinished());
      h.clock.advance(const Duration(seconds: 92));
      h.ticker.tick();
      await h.settle();
      expect(h.state.phase, GuessPhase.result);
      expect(h.state.result, isNull);
      expect(h.state.actionError, isNull);

      await h.controller.nextRound();
      expect(h.state.phase, GuessPhase.finished);
      expect(h.state.actionError, isNull);
    });

    test('ticker stops in result and in finished', () async {
      await openTimed();
      h.controller.setPin(_pin);
      h.api.guessResults.add(makeResult());
      await h.controller.submit();
      expect(h.ticker.running, isFalse);

      h.api.startRounds.add(
        makeStart(null, game: makeGame(total: 7000, played: 5)),
      );
      await h.controller.nextRound();
      expect(h.state.phase, GuessPhase.finished);
      expect(h.ticker.running, isFalse);
    });

    test(
      'time-up notice a hair early (guess_incomplete): retried, no error',
      () async {
        await openTimed();
        h.api.guessResults
          ..add(const GuessIncomplete())
          ..add(makeResult(timedOut: true));

        h.clock.advance(const Duration(seconds: 91));
        h.ticker.tick();
        await h.settle();
        expect(h.api.submits.length, 1);
        expect(h.state.phase, GuessPhase.playing);
        expect(h.state.actionError, isNull);

        h.ticker.tick(); // before the 1 s delay: nothing
        await h.settle();
        expect(h.api.submits.length, 1);

        h.clock.advance(const Duration(milliseconds: 1100));
        h.ticker.tick();
        await h.settle();
        expect(h.api.submits.length, 2);
        expect(h.state.phase, GuessPhase.result);
      },
    );

    test(
      'guess_incomplete forever: gives up after 3 tries with the error',
      () async {
        await openTimed();
        for (var i = 0; i < 3; i++) {
          h.api.guessResults.add(const GuessIncomplete());
        }
        h.clock.advance(const Duration(seconds: 91));
        for (var i = 0; i < 6; i++) {
          h.ticker.tick();
          await h.settle();
          h.clock.advance(const Duration(seconds: 2));
        }
        expect(h.api.submits.length, GuessController.maxAutoRetries);
        expect(h.state.phase, GuessPhase.playing);
        expect(h.state.actionError, isA<GuessIncomplete>());
      },
    );

    for (final closed in <GameError>[
      const RoundAlreadyGuessed(),
      const RoundClosed(),
      const GameFinished(),
    ]) {
      test('${closed.code}: no error screen, 0-point timed-out round, '
          'next round continues', () async {
        await openTimed();
        h.controller.setPin(_pin);
        h.api.guessResults.add(closed);
        // start_round closes the expired round and returns the next one.
        h.api.startRounds.add(
          makeStart(
            makeRound(id: 'round-2', number: 2),
            game: makeGame(total: 4000, played: 1),
          ),
        );

        h.clock.advance(const Duration(seconds: 92));
        h.ticker.tick();
        await h.settle();

        expect(h.state.phase, GuessPhase.result);
        expect(h.state.result, isNull, reason: 'time-up view, no answer');
        expect(h.state.actionError, isNull);
        expect(h.state.game!.totalScore, 4000);
        expect(h.ticker.running, isFalse);

        // "Next round" uses the already fetched round (no extra start_round).
        final startCalls = h.api.calls.where((c) => c == 'startRound').length;
        await h.controller.nextRound();
        expect(h.api.calls.where((c) => c == 'startRound').length, startCalls);
        expect(h.state.phase, GuessPhase.playing);
        expect(h.state.round!.roundId, 'round-2');
      });
    }

    test('closed round on the last round: next -> finished', () async {
      await openTimed();
      h.api.guessResults.add(const RoundAlreadyGuessed());
      h.api.startRounds.add(
        makeStart(null, game: makeGame(total: 4000, played: 5)),
      );
      h.clock.advance(const Duration(seconds: 92));
      h.ticker.tick();
      await h.settle();
      expect(h.state.phase, GuessPhase.result);

      await h.controller.nextRound();
      expect(h.state.phase, GuessPhase.finished);
    });

    test('network error on the auto submit retries on a later tick', () async {
      await openTimed();
      h.api.guessResults
        ..add(const NetworkError())
        ..add(makeResult(timedOut: true));
      h.clock.advance(const Duration(seconds: 91));
      h.ticker.tick();
      await h.settle();
      expect(h.state.phase, GuessPhase.playing);
      expect(h.state.actionError, isA<NetworkError>());

      h.clock.advance(const Duration(seconds: 3));
      h.ticker.tick();
      await h.settle();
      expect(h.state.phase, GuessPhase.result);
    });
  });
}
