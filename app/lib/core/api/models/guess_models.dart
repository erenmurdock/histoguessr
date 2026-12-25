import '../../map/geo_point.dart';
import '../json_reader.dart';
import 'game_models.dart';
import 'round_models.dart';

/// The guess as the server recorded it. Null on a timed-out round.
class GuessEcho {
  const GuessEcho({required this.year, required this.point});

  final int year;
  final GeoPoint point;
}

class ScoreBreakdown {
  const ScoreBreakdown({
    required this.yearScore,
    required this.locationScore,
    required this.hintPenalty,
    required this.roundScore,
    required this.yearError,
    required this.distanceKm,
    required this.distanceScaleKm,
  });

  factory ScoreBreakdown.fromJson(JsonReader r) => ScoreBreakdown(
    yearScore: r.integer('year_score'),
    locationScore: r.integer('location_score'),
    hintPenalty: r.integer('hint_penalty'),
    roundScore: r.integer('round_score'),
    yearError: r.optNumber('year_error'),
    distanceKm: r.optNumber('distance_km'),
    distanceScaleKm: r.optNumber('distance_scale_km'),
  );

  final int yearScore;
  final int locationScore;
  final int hintPenalty;
  final int roundScore;

  /// Null on a timed-out round.
  final double? yearError;
  final double? distanceKm;
  final double? distanceScaleKm;
}

/// The hidden answer; exists only inside a [GuessResult] (after the guess).
class RoundAnswer {
  const RoundAnswer({
    required this.yearMin,
    required this.yearMax,
    required this.point,
    required this.acceptanceRadiusKm,
    required this.locationLabelTr,
    required this.locationLabelEn,
    required this.resultTitleTr,
    required this.resultTitleEn,
    required this.sourceUrl,
    required this.author,
    required this.license,
    required this.aiModel,
    required this.aiGeneratedOn,
  });

  factory RoundAnswer.fromJson(JsonReader r) => RoundAnswer(
    yearMin: r.integer('year_min'),
    yearMax: r.integer('year_max'),
    point: GeoPoint(r.number('lat'), r.number('lng')),
    acceptanceRadiusKm: r.number('acceptance_radius_km'),
    locationLabelTr: r.optString('location_label_tr'),
    locationLabelEn: r.optString('location_label_en'),
    resultTitleTr: r.optString('result_title_tr'),
    resultTitleEn: r.optString('result_title_en'),
    sourceUrl: r.optString('source_url'),
    author: r.optString('author'),
    license: r.optString('license'),
    aiModel: r.optString('ai_model'),
    aiGeneratedOn: r.optString('ai_generated_on'),
  );

  /// Astronomical years (1 BC = 0).
  final int yearMin;
  final int yearMax;
  final GeoPoint point;
  final double acceptanceRadiusKm;
  final String? locationLabelTr;
  final String? locationLabelEn;

  /// Place of the answer in the app language; null when there is none.
  String? locationLabelFor(String languageCode) =>
      placeLabel(languageCode == 'tr' ? locationLabelTr : locationLabelEn);
  final String? resultTitleTr;
  final String? resultTitleEn;
  final String? sourceUrl;
  final String? author;
  final String? license;
  final String? aiModel;
  final String? aiGeneratedOn;
}

/// The story of a closed round (A11.2). Plain text: never interpreted as
/// HTML or Markdown. Exists only after the guess.
class RoundStory {
  const RoundStory({required this.tr, this.en, this.sourceUrl});

  factory RoundStory.fromJson(JsonReader r) => RoundStory(
    tr: r.string('story_tr'),
    en: r.optString('story_en'),
    sourceUrl: r.optString('story_source_url'),
  );

  final String tr;
  final String? en;
  final String? sourceUrl;

  /// The story in [languageCode]; English falls back to Turkish when empty.
  String textFor(String languageCode) {
    final english = en?.trim() ?? '';
    if (languageCode == 'en' && english.isNotEmpty) return english;
    return tr.trim();
  }

  /// [sourceUrl] when it is an absolute http(s) address, otherwise null
  /// (nothing else is ever opened).
  Uri? get sourceUri {
    final raw = sourceUrl?.trim() ?? '';
    if (raw.isEmpty) return null;
    final uri = Uri.tryParse(raw);
    if (uri == null || !uri.hasAuthority || uri.host.isEmpty) return null;
    return uri.scheme == 'http' || uri.scheme == 'https' ? uri : null;
  }
}

/// `submit_guess` result (and the `result` of `resume_game`, A11.1).
class GuessResult {
  const GuessResult({
    required this.roundId,
    required this.roundNumber,
    required this.timedOut,
    required this.guess,
    required this.score,
    required this.answer,
    required this.game,
    this.allHints = const [],
    this.story,
  });

  factory GuessResult.fromJson(Object? json) =>
      GuessResult.fromReader(JsonReader.root(json));

  factory GuessResult.fromReader(JsonReader r) {
    final g = r.object('guess');
    final year = g.optInteger('year');
    final lat = g.optNumber('lat');
    final lng = g.optNumber('lng');
    final story = r.optObject('story');
    return GuessResult(
      roundId: r.string('round_id'),
      roundNumber: r.integer('round_number'),
      timedOut: r.boolean('timed_out'),
      guess: (year == null || lat == null || lng == null)
          ? null
          : GuessEcho(year: year, point: GeoPoint(lat, lng)),
      score: ScoreBreakdown.fromJson(r.object('score')),
      answer: RoundAnswer.fromJson(r.object('answer')),
      game: GameSummary.fromJson(r.object('game')),
      allHints: [for (final h in r.optObjects('hints')) HintCard.fromJson(h)]
        ..sort((a, b) => a.position.compareTo(b.position)),
      story: story == null ? null : RoundStory.fromJson(story),
    );
  }

  final String roundId;
  final int roundNumber;
  final bool timedOut;
  final GuessEcho? guess;
  final ScoreBreakdown score;
  final RoundAnswer answer;
  final GameSummary game;

  /// A11.1: every hint card of the image (revealed or not), in order. Empty
  /// from a server without A11.1.
  final List<HintCard> allHints;

  /// A11.2: null when the image has no story.
  final RoundStory? story;
}

/// [label] trimmed; null when it is missing or blank.
String? placeLabel(String? label) {
  final text = label?.trim() ?? '';
  return text.isEmpty ? null : text;
}
