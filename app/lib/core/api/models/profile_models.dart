import '../json_reader.dart';
import 'identity_models.dart';

/// Average round score of one era (`get_profile_overview`, A7.3).
class EraAverage {
  const EraAverage({
    required this.eraId,
    required this.averageRoundScore,
    required this.rounds,
  });

  factory EraAverage.fromJson(JsonReader r) => EraAverage(
    eraId: r.string('era_id'),
    averageRoundScore: r.optInteger('average_round_score'),
    rounds: r.integer('rounds'),
  );

  final String eraId;

  /// Null when the player has no completed round in this era.
  final int? averageRoundScore;
  final int rounds;
}

/// One of the last completed games.
class RecentGame {
  const RecentGame({
    required this.gameId,
    required this.isDaily,
    required this.dailyDate,
    required this.finishedAt,
    required this.totalScore,
    required this.eraIds,
    required this.regionId,
    required this.kind,
  });

  factory RecentGame.fromJson(JsonReader r) {
    final f = r.object('filters');
    return RecentGame(
      gameId: r.string('game_id'),
      isDaily: r.string('mode') == 'daily',
      dailyDate: r.optString('daily_date'),
      finishedAt: r.dateTime('finished_at'),
      totalScore: r.integer('total_score'),
      eraIds: f.strings('era_ids'),
      regionId: f.optString('region_id'),
      kind: f.optString('kind'),
    );
  }

  final String gameId;
  final bool isDaily;
  final String? dailyDate;
  final DateTime finishedAt;
  final int totalScore;

  /// Empty = all eras.
  final List<String> eraIds;

  /// Null = world.
  final String? regionId;

  /// `real` | `ai` | null (both).
  final String? kind;
}

/// `get_profile_overview` (A7.3): numbers about COMPLETED games only; no
/// answer data.
class ProfileOverview {
  const ProfileOverview({
    required this.displayName,
    required this.memberSince,
    required this.gamesPlayed,
    required this.averageScore,
    required this.bestScore,
    required this.dailyStreak,
    required this.eras,
    required this.recent,
    this.avatarId,
    this.nicknameSetAt,
    this.changes,
  });

  factory ProfileOverview.fromJson(Object? json) {
    final r = JsonReader.root(json);
    final profile = r.object('profile');
    final stats = r.object('stats');
    final nickname = profile.optObject('nickname');
    return ProfileOverview(
      displayName: profile.optString('display_name'),
      memberSince: profile.dateTime('created_at'),
      avatarId: profile.optInteger('avatar_id'),
      nicknameSetAt: profile.optDateTime('nickname_set_at'),
      changes: nickname == null ? null : NicknameChangeState.fromJson(nickname),
      gamesPlayed: stats.integer('games_played'),
      averageScore: stats.optInteger('average_score'),
      bestScore: stats.optInteger('best_score'),
      dailyStreak: stats.integer('daily_streak'),
      eras: [for (final e in r.objects('eras')) EraAverage.fromJson(e)],
      recent: [for (final e in r.objects('recent')) RecentGame.fromJson(e)],
    );
  }

  final String? displayName;
  final DateTime memberSince;
  final int gamesPlayed;
  final int? averageScore;
  final int? bestScore;
  final int dailyStreak;
  final List<EraAverage> eras;
  final List<RecentGame> recent;

  /// A11.0a (null with an older server).
  final int? avatarId;
  final DateTime? nicknameSetAt;
  final NicknameChangeState? changes;

  bool get hasGames => gamesPlayed > 0;

  /// The same overview with a new name / avatar / change state (after
  /// `set_profile`; the numbers do not change).
  ProfileOverview withIdentity(ProfileIdentity id) => ProfileOverview(
    displayName: id.displayName,
    memberSince: memberSince,
    gamesPlayed: gamesPlayed,
    averageScore: averageScore,
    bestScore: bestScore,
    dailyStreak: dailyStreak,
    eras: eras,
    recent: recent,
    avatarId: id.avatarId,
    nicknameSetAt: id.nicknameSetAt,
    changes: id.changes,
  );
}
