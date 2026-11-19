import '../map/geo_point.dart';
import 'models/game_models.dart';
import 'models/guess_models.dart';
import 'models/merge_models.dart';
import 'models/round_models.dart';
import 'models/summary_models.dart';

/// The only way the app talks to game logic: the 10 server RPCs (A3.2/A3.3/A5.5/A7.2).
/// Every method throws [GameError] (never a raw exception).
abstract interface class GameApi {
  Future<FreeGameCount> countFreeGameImages(FreeGameFilters filters);

  /// [roundTimeLimitSeconds]: null (untimed), 30, 60 or 120.
  Future<FreeGameCreated> createFreeGame(
    FreeGameFilters filters, {
    int? roundTimeLimitSeconds,
  });

  /// Active eras and regions in display order (own-readable lookup tables,
  /// A2.2 `eras_select_all` / `regions_select_all`; no RPC).
  Future<FilterOptions> getFilterOptions();

  Future<RoundStart> startRound(String gameId);

  Future<HintReveal> revealHint(String roundId);

  /// [point] null (and [year] null) = "time is up" notice.
  Future<GuessResult> submitGuess(
    String roundId, {
    required int? year,
    required GeoPoint? point,
  });

  Future<DailyGame> startDailyGame();

  Future<DailyStatus> getDailyStatus();

  /// The finished game of the player, round by round (A5.5). Throws
  /// [GameNotFinished] while the game is still open and [GameNotFound] when it
  /// does not exist or belongs to someone else.
  Future<FinishedGame> getGameSummary(String gameId);

  /// Mode, daily date and region filter of the player's own game. Throws
  /// [GameNotFound] when the game does not exist or belongs to someone else.
  Future<GameMeta> getGameMeta(String gameId);

  /// A7.2: a guest's single-use transfer token (30 minutes). Throws
  /// [NotAnonymous] for a permanent account and [TooManyTickets] past 5 valid
  /// tickets. The token is a secret: never log or show it.
  Future<String> createMergeTicket();

  /// A7.2: moves the guest's games to the signed-in permanent account.
  /// Throws [TicketInvalid] for every unusable token and [NotPermanent] for
  /// a guest caller.
  Future<MergeResult> claimMergeTicket(String token);

  /// Number of the player's own games (own-readable `games`, no RPC); used to
  /// skip ticket creation for a guest who never played (A7.2).
  Future<int> countOwnGames();
}
