import '../map/geo_point.dart';
import 'models/admin_models.dart';
import 'models/game_models.dart';
import 'models/guess_models.dart';
import 'models/merge_models.dart';
import 'models/profile_models.dart';
import 'models/round_models.dart';
import 'models/summary_models.dart';

/// The only way the app talks to game logic: the 15 server RPCs (A3.2/A3.3/A5.5/A7.2/A7.3/A8.1).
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

  /// A7.3: numbers for the profile page (completed games only). Throws
  /// [NotPermanent] for a guest.
  Future<ProfileOverview> getProfileOverview();

  /// A7.3: everything stored about the account as a JSON document. Contains
  /// personal data: never log it.
  Future<Map<String, dynamic>> exportMyData();

  /// A7.3: deletes the account for good. Sends the constant confirmation
  /// the server wants; the typed confirmation word is checked by the caller.
  /// Throws [ReauthRequired], [AdminAccount], [NotPermanent].
  Future<void> deleteMyAccount();

  /// A7.3: sets the display name (trimmed, 2-30 characters, no control
  /// characters). Throws [InvalidDisplayName].
  Future<void> updateDisplayName(String name);

  /// A7.3: stores the language choice on the profile (best effort).
  Future<void> updateProfileLocale(String languageCode);

  /// A8.1: is the caller an admin, is a TOTP factor verified, current aal.
  /// Never throws for a signed-in caller; only used for menus and redirects.
  Future<AdminStatus> getAdminStatus();

  /// A8.1: one page of images WITH their answers (admin + aal2 only). Throws
  /// [AdminRequired] for anyone who is not an admin and [MfaRequired] for an
  /// admin session below aal2. The answers are secret: never log them.
  ///
  /// [status] (`draft` | `review` | `published`), [kind] (`real` | `ai`) and
  /// [query] (text search in title, id, place and country) are optional
  /// filters (A8.2); `total` is the filtered count. A bad value throws
  /// [InvalidFilter] / [InvalidQuery].
  Future<AdminImagePage> adminListImages({
    int limit = 50,
    int offset = 0,
    String? status,
    String? kind,
    String? query,
  });

  /// A8.2: image counts per status, the pool target and the scheduled daily
  /// days (admin + aal2 only; numbers, no image data).
  Future<AdminPoolStats> adminPoolStats();
}
