import '../json_reader.dart';

/// Free Play filters as sent to / echoed by the server.
class FreeGameFilters {
  const FreeGameFilters({this.eraIds, this.regionId, this.kind});

  factory FreeGameFilters.fromJson(JsonReader r) => FreeGameFilters(
    eraIds: r.strings('era_ids'),
    regionId: r.optString('region_id'),
    kind: r.optString('kind'),
  );

  /// Null or empty = all eras.
  final List<String>? eraIds;

  /// Null = world.
  final String? regionId;

  /// `real` | `ai` | null (both).
  final String? kind;
}

/// Active era and region ids for the Free Play setup (A6.1), in the server's
/// `sort_order`. The tables hold only ids and order: names live in l10n.
class FilterOptions {
  const FilterOptions({required this.eraIds, required this.regionIds});

  final List<String> eraIds;
  final List<String> regionIds;
}

/// `count_free_game_images` result. No image data.
class FreeGameCount {
  const FreeGameCount({required this.count, required this.enough});

  factory FreeGameCount.fromJson(Object? json) {
    final r = JsonReader.root(json);
    return FreeGameCount(
      count: r.integer('count'),
      enough: r.boolean('enough'),
    );
  }

  final int count;
  final bool enough;
}

/// Game progress block (`game` of start_round / submit_guess).
class GameSummary {
  const GameSummary({
    required this.gameId,
    required this.status,
    required this.totalScore,
    required this.roundsPlayed,
    required this.roundCount,
  });

  factory GameSummary.fromJson(JsonReader r) => GameSummary(
    gameId: r.string('game_id'),
    status: r.string('status'),
    totalScore: r.integer('total_score'),
    roundsPlayed: r.integer('rounds_played'),
    roundCount: r.integer('round_count'),
  );

  final String gameId;

  /// `in_progress` | `completed` | `abandoned`.
  final String status;
  final int totalScore;
  final int roundsPlayed;
  final int roundCount;
}

/// `create_free_game` result.
class FreeGameCreated {
  const FreeGameCreated({
    required this.gameId,
    required this.mode,
    required this.status,
    required this.roundCount,
    required this.roundTimeLimitSeconds,
    required this.filters,
    required this.totalScore,
  });

  factory FreeGameCreated.fromJson(Object? json) {
    final r = JsonReader.root(json);
    return FreeGameCreated(
      gameId: r.string('game_id'),
      mode: r.string('mode'),
      status: r.string('status'),
      roundCount: r.integer('round_count'),
      roundTimeLimitSeconds: r.optInteger('round_time_limit_seconds'),
      filters: FreeGameFilters.fromJson(r.object('filters')),
      totalScore: r.integer('total_score'),
    );
  }

  final String gameId;
  final String mode;
  final String status;
  final int roundCount;

  /// Null = untimed.
  final int? roundTimeLimitSeconds;
  final FreeGameFilters filters;
  final int totalScore;
}

/// `start_daily_game` result.
class DailyGame {
  const DailyGame({
    required this.gameId,
    required this.status,
    required this.dailyDate,
    required this.roundCount,
    required this.roundTimeLimitSeconds,
    required this.totalScore,
    required this.roundsPlayed,
    required this.existing,
  });

  factory DailyGame.fromJson(Object? json) {
    final r = JsonReader.root(json);
    return DailyGame(
      gameId: r.string('game_id'),
      status: r.string('status'),
      dailyDate: r.string('daily_date'),
      roundCount: r.integer('round_count'),
      roundTimeLimitSeconds: r.optInteger('round_time_limit_seconds'),
      totalScore: r.integer('total_score'),
      roundsPlayed: r.integer('rounds_played'),
      existing: r.boolean('existing'),
    );
  }

  final String gameId;
  final String status;

  /// Istanbul date, `yyyy-MM-dd`.
  final String dailyDate;
  final int roundCount;
  final int? roundTimeLimitSeconds;
  final int totalScore;
  final int roundsPlayed;

  /// True when today's game already existed.
  final bool existing;
}

/// One already guessed round in `get_daily_status`. No answer, no image.
class DailyRoundResult {
  const DailyRoundResult({
    required this.roundNumber,
    required this.yearScore,
    required this.locationScore,
    required this.roundScore,
    required this.timedOut,
  });

  factory DailyRoundResult.fromJson(JsonReader r) => DailyRoundResult(
    roundNumber: r.integer('round_number'),
    yearScore: r.integer('year_score'),
    locationScore: r.integer('location_score'),
    roundScore: r.integer('round_score'),
    timedOut: r.boolean('timed_out'),
  );

  final int roundNumber;
  final int yearScore;
  final int locationScore;
  final int roundScore;
  final bool timedOut;
}

enum DailyState {
  notStarted('not_started'),
  inProgress('in_progress'),
  completed('completed');

  const DailyState(this.wire);

  final String wire;
}

/// `get_daily_status` result (read only; no game id).
class DailyStatus {
  const DailyStatus({
    required this.dailyDate,
    required this.state,
    required this.totalScore,
    required this.roundCount,
    required this.rounds,
    required this.nextDailyStartsAt,
    required this.serverNow,
  });

  factory DailyStatus.fromJson(Object? json) {
    final r = JsonReader.root(json);
    final wire = r.string('status');
    final state = DailyState.values.where((s) => s.wire == wire);
    if (state.isEmpty) throw ApiParseException('status', 'bilinen durum');
    return DailyStatus(
      dailyDate: r.string('daily_date'),
      state: state.first,
      totalScore: r.integer('total_score'),
      roundCount: r.integer('round_count'),
      rounds: [
        for (final x in r.objects('rounds')) DailyRoundResult.fromJson(x),
      ],
      nextDailyStartsAt: r.dateTime('next_daily_starts_at'),
      serverNow: r.dateTime('server_now'),
    );
  }

  final String dailyDate;
  final DailyState state;
  final int totalScore;
  final int roundCount;
  final List<DailyRoundResult> rounds;
  final DateTime nextDailyStartsAt;
  final DateTime serverNow;
}

/// Own `games` row, three columns only (read through the `games_select_own`
/// policy; no RPC): enough to label and configure the guess screen after a
/// reload or a direct URL.
class GameMeta {
  const GameMeta({
    required this.isDaily,
    required this.dailyDate,
    required this.regionId,
    this.totalScore,
  });

  factory GameMeta.fromJson(Object? json) {
    final r = JsonReader.root(json);
    final mode = r.string('mode');
    if (mode != 'free' && mode != 'daily') {
      throw ApiParseException('mode', 'free | daily');
    }
    return GameMeta(
      isDaily: mode == 'daily',
      dailyDate: r.optString('daily_date'),
      regionId: r.optString('filter_region_id'),
      totalScore: r.optInteger('total_score'),
    );
  }

  final bool isDaily;

  /// `games.total_score` when the row was read (null in older fakes); lets the
  /// finished view show the total after a reload (A5.4 follow-up).
  final int? totalScore;

  /// ISO date (`2026-11-17`) for daily games, else null.
  final String? dailyDate;

  /// Free-play region filter; null = world (always null for daily).
  final String? regionId;
}
