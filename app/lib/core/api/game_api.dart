import '../map/geo_point.dart';
import 'models/game_models.dart';
import 'models/guess_models.dart';
import 'models/round_models.dart';

/// The only way the app talks to game logic: the 7 server RPCs (A3.2/A3.3).
/// Every method throws [GameError] (never a raw exception).
abstract interface class GameApi {
  Future<FreeGameCount> countFreeGameImages(FreeGameFilters filters);

  /// [roundTimeLimitSeconds]: null (untimed), 30, 60 or 120.
  Future<FreeGameCreated> createFreeGame(
    FreeGameFilters filters, {
    int? roundTimeLimitSeconds,
  });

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

  /// Mode, daily date and region filter of the player's own game. Throws
  /// [GameNotFound] when the game does not exist or belongs to someone else.
  Future<GameMeta> getGameMeta(String gameId);
}
