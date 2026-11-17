import 'dart:async';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:histoguessr/core/api/game_api.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/game_models.dart';
import 'package:histoguessr/core/api/models/guess_models.dart';
import 'package:histoguessr/core/api/models/round_models.dart';
import 'package:histoguessr/core/auth/auth_gateway.dart';
import 'package:histoguessr/core/map/geo_point.dart';
import 'package:histoguessr/core/providers.dart';
import 'package:histoguessr/core/storage/image_url_builder.dart';
import 'package:histoguessr/features/guess/guess_providers.dart';

const String fakeKey = '0123456789abcdef0123456789abcdef.webp';

/// Scripted [GameApi]: queue responses (or [GameError]s) per method; every
/// call is recorded in [calls].
class FakeGameApi implements GameApi {
  final List<String> calls = [];
  final List<({String roundId, int? year, GeoPoint? point})> submits = [];

  GameMeta meta = const GameMeta(
    isDaily: false,
    dailyDate: null,
    regionId: null,
  );
  Object? metaError;
  final List<Object> startRounds = [];
  final List<Object> reveals = [];
  final List<Object> guessResults = [];

  /// When set, `submitGuess` waits for it (keeps a submission in flight).
  Completer<void>? submitGate;

  Object _next(List<Object> queue, String name) {
    if (queue.isEmpty) throw StateError('No scripted response for $name');
    final item = queue.removeAt(0);
    if (item is GameError) throw item;
    return item;
  }

  @override
  Future<GameMeta> getGameMeta(String gameId) async {
    calls.add('getGameMeta');
    final e = metaError;
    if (e is GameError) throw e;
    return meta;
  }

  @override
  Future<RoundStart> startRound(String gameId) async {
    calls.add('startRound');
    return _next(startRounds, 'startRound') as RoundStart;
  }

  @override
  Future<HintReveal> revealHint(String roundId) async {
    calls.add('revealHint');
    return _next(reveals, 'revealHint') as HintReveal;
  }

  @override
  Future<GuessResult> submitGuess(
    String roundId, {
    required int? year,
    required GeoPoint? point,
  }) async {
    calls.add('submitGuess');
    submits.add((roundId: roundId, year: year, point: point));
    final gate = submitGate;
    if (gate != null) await gate.future;
    return _next(guessResults, 'submitGuess') as GuessResult;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

/// Hand-driven wall clock.
class FakeClock {
  FakeClock(this.now);
  DateTime now;
  DateTime call() => now;
  void advance(Duration d) => now = now.add(d);
}

/// Hand-driven ticker: the controller's periodic callback is [onTick].
class FakeTicker {
  void Function()? onTick;
  int starts = 0;
  bool get running => onTick != null;

  TickScheduler get scheduler => (callback) {
    onTick = callback;
    starts++;
    return () => onTick = null;
  };

  void tick() => onTick?.call();
}

final DateTime t0 = DateTime.utc(2026, 11, 17, 12);

HintCard hintCard(int n) => HintCard(
  position: n,
  titleTr: 'Başlık $n',
  titleEn: 'Title $n',
  bodyTr: 'Gövde $n',
  bodyEn: 'Body $n',
);

RoundView makeRound({
  String id = 'round-1',
  int number = 1,
  DateTime? deadline,
  DateTime? serverNow,
  int hintsAvailable = 3,
  List<HintCard> hints = const [],
  String kind = 'real',
}) => RoundView(
  roundId: id,
  roundNumber: number,
  startedAt: t0,
  deadlineAt: deadline,
  serverNow: serverNow ?? t0,
  resumed: false,
  hintsRevealed: hints.length,
  hintsAvailable: hintsAvailable,
  hints: hints,
  image: RoundImage(storageKey: fakeKey, kind: kind, width: 1600, height: 1067),
);

GameSummary makeGame({
  int total = 0,
  int played = 0,
  int roundCount = 5,
  String status = 'in_progress',
}) => GameSummary(
  gameId: 'g1',
  status: status,
  totalScore: total,
  roundsPlayed: played,
  roundCount: roundCount,
);

RoundStart makeStart(RoundView? round, {GameSummary? game}) =>
    RoundStart(game: game ?? makeGame(), round: round);

GuessResult makeResult({
  String roundId = 'round-1',
  int number = 1,
  bool timedOut = false,
  int yearScore = 4000,
  int locationScore = 3000,
  int guessYear = 1900,
  GeoPoint guessPoint = const GeoPoint(39, 35),
  int yearMin = 1905,
  int yearMax = 1905,
  GeoPoint answerPoint = const GeoPoint(41, 29),
  double acceptanceRadiusKm = 10,
  int hintPenalty = 0,
  double distanceKm = 321,
  String? author,
  String? license,
  String? titleTr = 'Galata Köprüsü',
  String? titleEn = 'Galata Bridge',
  GameSummary? game,
}) {
  final year = timedOut ? 0 : yearScore;
  final location = timedOut ? 0 : locationScore;
  final total = timedOut ? 0 : (year + location - hintPenalty).clamp(0, 10000);
  return GuessResult(
    roundId: roundId,
    roundNumber: number,
    timedOut: timedOut,
    guess: timedOut ? null : GuessEcho(year: guessYear, point: guessPoint),
    score: ScoreBreakdown(
      yearScore: year,
      locationScore: location,
      hintPenalty: hintPenalty,
      roundScore: total,
      yearError: 5,
      distanceKm: distanceKm,
      distanceScaleKm: 1500,
    ),
    answer: RoundAnswer(
      yearMin: yearMin,
      yearMax: yearMax,
      point: answerPoint,
      acceptanceRadiusKm: acceptanceRadiusKm,
      locationLabelTr: 'İstanbul',
      locationLabelEn: 'Istanbul',
      resultTitleTr: titleTr,
      resultTitleEn: titleEn,
      sourceUrl: null,
      author: author,
      license: license,
      aiModel: null,
      aiGeneratedOn: null,
    ),
    game: game ?? makeGame(total: 7000, played: 1),
  );
}

/// Provider overrides shared by controller and screen tests.
List<Override> guessOverrides({
  required FakeGameApi api,
  required FakeClock clock,
  FakeTicker? ticker,
  int placeRetries = 0,
}) => [
  gameApiProvider.overrideWithValue(api),
  placeLookupRetriesProvider.overrideWithValue(placeRetries),
  clockProvider.overrideWithValue(clock.call),
  if (ticker != null) tickSchedulerProvider.overrideWithValue(ticker.scheduler),
  sessionProvider.overrideWith(
    (ref) async => const SessionInfo(userId: 'user-1234567', isAnonymous: true),
  ),
  imageUrlBuilderProvider.overrideWithValue(
    ImageUrlBuilder('https://img.example.test'),
  ),
];
