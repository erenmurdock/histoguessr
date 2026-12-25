import '../../map/geo_point.dart';
import '../json_reader.dart';
import 'guess_models.dart';

/// One round of a finished game (`get_game_summary`, A5.5).
class FinishedRound {
  const FinishedRound({
    required this.roundNumber,
    required this.storageKey,
    required this.kind,
    required this.yearMin,
    required this.yearMax,
    required this.answerPoint,
    required this.locationLabelTr,
    required this.locationLabelEn,
    required this.titleTr,
    required this.titleEn,
    required this.guess,
    required this.timedOut,
    required this.yearScore,
    required this.locationScore,
    required this.hintPenalty,
    required this.roundScore,
    required this.yearError,
    required this.distanceKm,
    this.story,
  });

  factory FinishedRound.fromJson(JsonReader r) {
    final image = r.object('image');
    final answer = r.object('answer');
    final score = r.object('score');
    final g = r.optObject('guess');
    final story = r.optObject('story');
    return FinishedRound(
      roundNumber: r.integer('round_number'),
      storageKey: image.string('storage_key'),
      kind: image.string('kind'),
      yearMin: answer.integer('year_min'),
      yearMax: answer.integer('year_max'),
      answerPoint: GeoPoint(answer.number('lat'), answer.number('lng')),
      locationLabelTr: answer.optString('location_label_tr'),
      locationLabelEn: answer.optString('location_label_en'),
      titleTr: answer.optString('result_title_tr'),
      titleEn: answer.optString('result_title_en'),
      guess: g == null
          ? null
          : GuessEcho(
              year: g.integer('year'),
              point: GeoPoint(g.number('lat'), g.number('lng')),
            ),
      timedOut: r.boolean('timed_out'),
      yearScore: score.integer('year_score'),
      locationScore: score.integer('location_score'),
      hintPenalty: score.integer('hint_penalty'),
      roundScore: score.integer('round_score'),
      yearError: score.optNumber('year_error'),
      distanceKm: score.optNumber('distance_km'),
      story: story == null ? null : RoundStory.fromJson(story),
    );
  }

  /// A11.2: the story of the round's image; null without one (or from a
  /// server without A11.2).
  final RoundStory? story;

  final int roundNumber;
  final String storageKey;

  /// `real` | `ai`.
  final String kind;

  /// Astronomical years.
  final int yearMin;
  final int yearMax;
  final GeoPoint answerPoint;
  final String? locationLabelTr;
  final String? locationLabelEn;

  /// Place of the answer in the app language; null when there is none.
  String? locationLabelFor(String languageCode) =>
      placeLabel(languageCode == 'tr' ? locationLabelTr : locationLabelEn);
  final String? titleTr;
  final String? titleEn;

  /// Null when the round timed out without a guess.
  final GuessEcho? guess;
  final bool timedOut;
  final int yearScore;
  final int locationScore;
  final int hintPenalty;
  final int roundScore;

  /// Years outside the answer range (0 inside); null without a guess.
  final double? yearError;
  final double? distanceKm;

  bool get isAi => kind == 'ai';

  /// Answer title in [languageCode] (falls back to the other language).
  String? titleFor(String languageCode) {
    final primary = languageCode == 'tr' ? titleTr : titleEn;
    final other = languageCode == 'tr' ? titleEn : titleTr;
    final p = primary?.trim() ?? '';
    if (p.isNotEmpty) return p;
    final o = other?.trim() ?? '';
    return o.isEmpty ? null : o;
  }
}

/// `get_game_summary` result: a finished game, round by round.
class FinishedGame {
  const FinishedGame({
    required this.gameId,
    required this.isDaily,
    required this.dailyDate,
    required this.regionId,
    required this.kind,
    required this.totalScore,
    required this.roundCount,
    required this.finishedAt,
    required this.rounds,
  });

  factory FinishedGame.fromJson(Object? json) {
    final r = JsonReader.root(json);
    final g = r.object('game');
    final mode = g.string('mode');
    if (mode != 'free' && mode != 'daily') {
      throw ApiParseException('game.mode', 'free | daily');
    }
    return FinishedGame(
      gameId: g.string('game_id'),
      isDaily: mode == 'daily',
      dailyDate: g.optString('daily_date'),
      regionId: g.optString('filter_region_id'),
      kind: g.optString('filter_kind'),
      totalScore: g.integer('total_score'),
      roundCount: g.integer('round_count'),
      finishedAt: g.optDateTime('finished_at'),
      rounds: [for (final x in r.objects('rounds')) FinishedRound.fromJson(x)],
    );
  }

  final String gameId;
  final bool isDaily;

  /// ISO date (`2026-11-17`) for daily games.
  final String? dailyDate;
  final String? regionId;
  final String? kind;
  final int totalScore;
  final int roundCount;
  final DateTime? finishedAt;
  final List<FinishedRound> rounds;
}
