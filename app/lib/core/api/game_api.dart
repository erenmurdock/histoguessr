import '../map/geo_point.dart';
import 'models/admin_models.dart';
import 'models/game_models.dart';
import 'models/guess_models.dart';
import 'models/identity_models.dart';
import 'models/merge_models.dart';
import 'models/profile_models.dart';
import 'models/resume_models.dart';
import 'models/round_models.dart';
import 'models/summary_models.dart';

/// The only way the app talks to game logic: the server RPCs
/// (A3.2/A3.3/A5.5/A7.2/A7.3/A8.1/A8.2/A8.3). The two upload RPCs of A8.3
/// (`admin_reserve_upload`, `admin_complete_upload`) are called by the upload
/// Edge Function, not from here.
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

  /// A11.1: the state of the player's own game for a page load: the open
  /// round (no answer), the result of the closed last round, no round yet,
  /// completed or abandoned. Closes an expired round with 0 points on the
  /// server. Throws [GameNotFound] for a missing or foreign game.
  Future<GameResume> resumeGame(String gameId);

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

  /// A11.0a: sets the caller's nickname and / or avatar (null = unchanged).
  /// The server owns every rule. Throws [NotPermanent] for a guest,
  /// [NicknameInvalid], [NicknameReserved], [NicknameTaken],
  /// [NicknameRateLimited], [AvatarInvalid].
  Future<ProfileIdentity> setProfile({String? displayName, int? avatarId});

  /// A11.0a: could the caller use this nickname? Availability and a reason
  /// code only. Throws [NicknameCheckLimited] when checked too often.
  Future<NicknameCheck> checkNickname(String name);

  /// A11.0a: the caller's own profile row (name, avatar, setup marker);
  /// null when no row is visible.
  Future<MyProfile?> getMyProfile();

  /// A7.3: stores the language choice on the profile (best effort).
  Future<void> updateProfileLocale(String languageCode);

  /// A8.1: is the caller an admin, is a TOTP factor verified, current aal.
  /// Never throws for a signed-in caller; only used for menus and redirects.
  Future<AdminStatus> getAdminStatus();

  /// A8.1: one page of images WITH their answers (admin + aal2 only). Throws
  /// [AdminRequired] for anyone who is not an admin and [MfaRequired] for an
  /// admin session below aal2. The answers are secret: never log them.
  ///
  /// [status] (`draft` | `review` | `published` | `archived` [A8.3; `draft`
  /// no longer lists archived images]), [kind] (`real` | `ai`) and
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

  /// A8.3: one image with its SECRET answer, hints, story and tags, the
  /// publish problems and the lock flags (admin + aal2). Throws
  /// [AdminImageError] `image_not_found`. Never log the result.
  Future<AdminImageDetail> adminGetImage(String imageId);

  /// A8.3: a new draft from a completed upload ([uploadId], made by the
  /// upload Edge Function) and the form [fields] (at least
  /// [AdminImageFields.draftKeys]). Throws [AdminImageError] for a field rule
  /// or an unusable upload.
  Future<AdminImageDetail> adminCreateImage({
    required String uploadId,
    required AdminImageFields fields,
  });

  /// A8.3: changes the given [fields] (and the file, with [uploadId]) of the
  /// image at [revision]. Throws [AdminImageError] `stale_image`,
  /// `image_locked`, `image_archived`, `not_publishable`, a field rule, ...
  Future<AdminImageDetail> adminUpdateImage(
    String imageId, {
    required int revision,
    AdminImageFields? fields,
    String? uploadId,
  });

  /// A8.3: [status] is one of [AdminImageStatus.all] (`draft` also restores
  /// an archived image). Throws [AdminImageError] `not_publishable`,
  /// `image_in_daily`, `image_archived`, `stale_image`, `invalid_status`.
  Future<AdminImageDetail> adminSetImageStatus(
    String imageId, {
    required int revision,
    required String status,
  });

  /// A8.5: permanently deletes draft images (1-100 ids) that were never
  /// published, are not archived and are used by no round or daily set. Each
  /// image is judged on its own: the result lists what went and what was
  /// skipped (`image_not_found`, `image_not_deletable`, `image_in_use`).
  /// Throws [AdminImageError] `invalid_ids` and the admin errors. The R2 files
  /// are removed afterwards by the cleanup function (`ImageCleanupApi`).
  Future<AdminDeleteResult> adminDeleteDraftImages(List<String> imageIds);
}
