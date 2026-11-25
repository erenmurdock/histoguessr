import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/game_models.dart';
import 'package:histoguessr/core/api/models/guess_models.dart';
import 'package:histoguessr/core/api/models/resume_models.dart';
import 'package:histoguessr/core/map/geo_point.dart';
import 'package:histoguessr/features/guess/guess_controller.dart';
import 'package:histoguessr/features/guess/guess_state.dart';

import '../../helpers/fake_game_api.dart';

/// A11.1: the guess screen opens with `resume_game` and rebuilds the round
/// result after a page reload (a new controller = a reloaded page).
class _Page {
  _Page(this.api) {
    container = ProviderContainer(
      overrides: guessOverrides(api: api, clock: clock, ticker: ticker),
    );
    container.listen(guessControllerProvider('g1'), (_, _) {});
  }

  final FakeGameApi api;
  final FakeClock clock = FakeClock(t0);
  final FakeTicker ticker = FakeTicker();
  late final ProviderContainer container;

  GuessState get state => container.read(guessControllerProvider('g1'));
  GuessController get controller =>
      container.read(guessControllerProvider('g1').notifier);

  Future<void> settle() async {
    for (var i = 0; i < 8; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  void dispose() => container.dispose();
}

const _pin = GeoPoint(39.9, 32.8);

final _story = RoundStory(
  tr: 'Köprü 1875 yılında açıldı.',
  en: 'The bridge opened in 1875.',
  sourceUrl: 'https://example.org/story',
);

GuessResult _closedResult({bool timedOut = false}) => makeResult(
  timedOut: timedOut,
  allHints: [hintCard(1), hintCard(2), hintCard(3)],
  story: _story,
);

void main() {
  test('guess -> reload: the same result again, no new round, no '
      'second submission', () async {
    // The first page: open the round and guess.
    final api = FakeGameApi();
    final first = _Page(api);
    api.startRounds.add(
      makeStart(makeRound(deadline: t0.add(const Duration(seconds: 60)))),
    );
    await first.settle();
    first.controller.setPin(_pin);
    final submitted = _closedResult();
    api.guessResults.add(submitted);
    await first.controller.submit();
    expect(first.state.phase, GuessPhase.result);
    first.dispose();

    // The reloaded page: the server returns the closed last round.
    api.calls.clear();
    api.resumes.add(
      ResumeResult(
        game: submitted.game,
        round: makeRound(deadline: t0.add(const Duration(seconds: 60))),
        result: submitted,
      ),
    );
    final page = _Page(api);
    addTearDown(page.dispose);
    await page.settle();

    expect(page.state.phase, GuessPhase.result);
    expect(identical(page.state.result, submitted), isTrue);
    expect(page.state.result!.score.roundScore, 7000);
    expect(page.state.result!.answer.resultTitleTr, 'Galata Köprüsü');
    expect(page.state.pin, submitted.guess!.point);
    expect(page.state.year, submitted.guess!.year);
    expect(page.state.resultHints.map((h) => h.position), [1, 2, 3]);
    expect(page.state.remaining, Duration.zero);
    expect(page.ticker.running, isFalse);
    expect(api.calls, ['getGameMeta', 'resumeGame']);

    // the closed round is never sent again
    await page.controller.submit(auto: true);
    expect(api.calls, isNot(contains('submitGuess')));

    // "Next round" starts the next one (start_round)
    api.startRounds.add(makeStart(makeRound(id: 'round-2', number: 2)));
    await page.controller.nextRound();
    expect(api.calls.last, 'startRound');
    expect(page.state.phase, GuessPhase.playing);
    expect(page.state.round!.roundId, 'round-2');
    expect(page.state.result, isNull);
  });

  test('reload without a guess: the open round, the timer goes on with the '
      'server clock, no answer', () async {
    final api = FakeGameApi();
    api.resumes.add(
      ResumeOpen(
        makeStart(
          makeRound(
            deadline: t0.add(const Duration(seconds: 60)),
            serverNow: t0.add(const Duration(seconds: 20)),
            hints: [hintCard(1)],
          ),
        ),
      ),
    );
    final page = _Page(api);
    addTearDown(page.dispose);
    await page.settle();

    expect(page.state.phase, GuessPhase.playing);
    expect(page.state.result, isNull);
    // local clock t0, server says t0+20 s: 40 s are left (not 60)
    expect(page.state.remaining, const Duration(seconds: 40));
    expect(page.state.hints, hasLength(1));
    expect(page.ticker.running, isTrue);
    expect(api.calls, ['getGameMeta', 'resumeGame']);

    // the countdown reaches zero: the usual automatic submission
    page.clock.advance(const Duration(seconds: 40));
    api.guessResults.add(_closedResult(timedOut: true));
    page.ticker.tick();
    await page.settle();
    expect(api.calls, contains('submitGuess'));
    expect(page.state.phase, GuessPhase.result);
  });

  test('an expired round closed by the server: its timed-out result', () async {
    final api = FakeGameApi();
    final closed = _closedResult(timedOut: true);
    api.resumes.add(
      ResumeResult(
        game: closed.game,
        round: makeRound(deadline: t0.subtract(const Duration(seconds: 30))),
        result: closed,
      ),
    );
    final page = _Page(api);
    addTearDown(page.dispose);
    await page.settle();

    expect(page.state.phase, GuessPhase.result);
    expect(page.state.result!.timedOut, isTrue);
    expect(page.state.result!.guess, isNull);
    expect(page.state.pin, isNull);
    expect(page.state.year, GuessState.defaultYear);
    expect(api.calls, isNot(contains('submitGuess')));
  });

  test('a completed game opens the Game Over view directly', () async {
    final api = FakeGameApi();
    api.resumes.add(
      ResumeCompleted(makeGame(status: 'completed', total: 31000, played: 5)),
    );
    final page = _Page(api);
    addTearDown(page.dispose);
    await page.settle();

    expect(page.state.phase, GuessPhase.finished);
    expect(page.state.game!.totalScore, 31000);
    expect(api.calls, ['getGameMeta', 'resumeGame']);
  });

  test(
    'an abandoned game keeps the pre-A11.1 behaviour (game_finished)',
    () async {
      final api = FakeGameApi()
        ..meta = const GameMeta(
          isDaily: false,
          dailyDate: null,
          regionId: null,
          totalScore: 9000,
        );
      api.resumes.add(ResumeAbandoned(makeGame(status: 'abandoned')));
      final page = _Page(api);
      addTearDown(page.dispose);
      await page.settle();
      expect(page.state.phase, GuessPhase.finished);
      expect(page.state.game!.totalScore, 9000);
      expect(api.calls, isNot(contains('startRound')));

      // without a readable total: the error card
      final api2 = FakeGameApi()..metaError = null;
      api2.resumes.add(ResumeAbandoned(makeGame(status: 'abandoned')));
      final page2 = _Page(api2);
      addTearDown(page2.dispose);
      await page2.settle();
      expect(page2.state.phase, GuessPhase.failed);
      expect(page2.state.error, isA<GameFinished>());
    },
  );

  test(
    'a foreign / missing game: the error card, nothing else asked',
    () async {
      final api = FakeGameApi();
      api.resumes.add(const GameNotFound());
      final page = _Page(api);
      addTearDown(page.dispose);
      await page.settle();
      expect(page.state.phase, GuessPhase.failed);
      expect(page.state.error, isA<GameNotFound>());
      expect(api.calls, ['getGameMeta', 'resumeGame']);
    },
  );

  test('result hints: every card from the server, else the revealed ones', () {
    final revealed = GuessState(hints: [hintCard(2)]);
    expect(revealed.resultHints.map((h) => h.position), [2]);
    final all = revealed.copyWith(result: _closedResult());
    expect(all.resultHints.map((h) => h.position), [1, 2, 3]);
  });
}
