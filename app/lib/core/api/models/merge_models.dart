import '../json_reader.dart';

/// `claim_merge_ticket` answer (A7.2).
class MergeResult {
  const MergeResult({
    required this.movedGames,
    required this.skippedDailyDates,
  });

  factory MergeResult.fromJson(Object? json) {
    final r = JsonReader.root(json);
    return MergeResult(
      movedGames: r.integer('moved_games'),
      skippedDailyDates: r.strings('skipped_daily_dates'),
    );
  }

  final int movedGames;

  /// Daily dates (`yyyy-MM-dd`) whose guest game stayed behind because the
  /// account had played that day.
  final List<String> skippedDailyDates;
}
