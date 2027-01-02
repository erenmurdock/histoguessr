import 'dart:async';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:histoguessr/core/api/game_api.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/admin_models.dart';
import 'package:histoguessr/core/api/models/game_models.dart';
import 'package:histoguessr/core/api/models/guess_models.dart';
import 'package:histoguessr/core/api/models/identity_models.dart';
import 'package:histoguessr/core/api/models/merge_models.dart';
import 'package:histoguessr/core/api/models/profile_models.dart';
import 'package:histoguessr/core/api/models/resume_models.dart';
import 'package:histoguessr/core/api/models/round_models.dart';
import 'package:histoguessr/core/api/models/summary_models.dart';
import 'package:histoguessr/core/auth/auth_gateway.dart';
import 'package:histoguessr/core/map/geo_point.dart';
import 'package:histoguessr/core/providers.dart';
import 'package:histoguessr/core/storage/image_url_builder.dart';
import 'package:histoguessr/features/guess/guess_providers.dart';
import 'package:histoguessr/features/onboarding/onboarding_controller.dart';
import 'package:histoguessr/features/onboarding/onboarding_storage.dart';

/// In-memory tour flag (A11.0b). Tests default to "seen" so the tour never
/// appears unasked (goldens and old tests unchanged).
class FakeOnboardingStorage implements OnboardingStorage {
  FakeOnboardingStorage({this.seen = true});

  bool seen;
  int writes = 0;

  @override
  Future<bool> isSeen() async => seen;

  @override
  Future<void> markSeen() async {
    seen = true;
    writes++;
  }
}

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

  /// `get_game_summary` answer: a [FinishedGame] or a [GameError]. Default: a
  /// finished 5-round game with 27.000 points.
  Object? summary;
  final List<Object> createdGames = [];
  int summaryCalls = 0;

  /// When set, `getGameSummary` waits for it (keeps the skeleton on screen).
  Completer<void>? summaryGate;

  /// When set, `createFreeGame` waits for it.
  Completer<void>? createGate;

  /// When set, `submitGuess` waits for it (keeps a submission in flight).
  Completer<void>? submitGate;

  /// When set, `startRound` waits for it (a slow next round, A12.3).
  Completer<void>? startRoundGate;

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
  Future<FinishedGame> getGameSummary(String gameId) async {
    calls.add('getGameSummary');
    summaryCalls++;
    final gate = summaryGate;
    if (gate != null) await gate.future;
    final s = summary ?? makeFinishedGame(total: 27000);
    if (s is GameError) throw s;
    return s as FinishedGame;
  }

  @override
  Future<FreeGameCreated> createFreeGame(
    FreeGameFilters filters, {
    int? roundTimeLimitSeconds,
  }) async {
    calls.add('createFreeGame');
    createdFilters.add(filters);
    createdTimeLimits.add(roundTimeLimitSeconds);
    final gate = createGate;
    if (gate != null) await gate.future;
    return _next(createdGames, 'createFreeGame') as FreeGameCreated;
  }

  FilterOptions options = const FilterOptions(
    eraIds: [
      'ancient',
      'medieval',
      'early_modern',
      'nineteenth_century',
      'early_twentieth',
      'modern',
    ],
    regionIds: [
      'turkey',
      'europe',
      'middle_east',
      'asia',
      'africa',
      'americas',
      'oceania',
    ],
  );
  Object? optionsError;

  /// When set, `getFilterOptions` waits for it (keeps the skeleton chips).
  Completer<void>? optionsGate;

  /// Scripted `count_free_game_images`: per call a [FreeGameCount] or error,
  /// or [countFor] when the queue is empty.
  final List<Object> counts = [];
  FreeGameCount Function(FreeGameFilters filters)? countFor;
  final List<FreeGameFilters> countedFilters = [];
  final List<FreeGameFilters> createdFilters = [];
  final List<int?> createdTimeLimits = [];

  /// Per-call gate for `countFreeGameImages` (race tests): the n-th call waits.
  final List<Completer<void>?> countGates = [];

  final List<Object> dailyGames = [];

  /// `get_daily_status` answers (a [DailyStatus] or a [GameError]); the last
  /// one repeats.
  final List<Object> dailyStatuses = [];
  int dailyStatusCalls = 0;

  /// When set, `getDailyStatus` waits for it (keeps the skeleton).
  Completer<void>? dailyStatusGate;

  @override
  Future<DailyStatus> getDailyStatus() async {
    calls.add('getDailyStatus');
    dailyStatusCalls++;
    final gate = dailyStatusGate;
    if (gate != null) await gate.future;
    if (dailyStatuses.isEmpty) throw StateError('No scripted daily status');
    final item = dailyStatuses.length > 1
        ? dailyStatuses.removeAt(0)
        : dailyStatuses.first;
    if (item is GameError) throw item;
    return item as DailyStatus;
  }

  @override
  Future<FilterOptions> getFilterOptions() async {
    calls.add('getFilterOptions');
    final gate = optionsGate;
    if (gate != null) await gate.future;
    final e = optionsError;
    if (e is GameError) throw e;
    return options;
  }

  @override
  Future<FreeGameCount> countFreeGameImages(FreeGameFilters filters) async {
    calls.add('countFreeGameImages');
    final index = countedFilters.length;
    countedFilters.add(filters);
    final gate = index < countGates.length ? countGates[index] : null;
    if (gate != null) await gate.future;
    if (counts.isNotEmpty) return _next(counts, 'count') as FreeGameCount;
    final f = countFor;
    if (f != null) return f(filters);
    return const FreeGameCount(count: 42, enough: true);
  }

  @override
  Future<DailyGame> startDailyGame() async {
    calls.add('startDailyGame');
    return _next(dailyGames, 'startDailyGame') as DailyGame;
  }

  @override
  Future<RoundStart> startRound(String gameId) async {
    calls.add('startRound');
    final gate = startRoundGate;
    if (gate != null) await gate.future;
    return _next(startRounds, 'startRound') as RoundStart;
  }

  /// Scripted `resume_game` answers ([GameResume] or [GameError]). Empty =
  /// "no round yet", so the controller falls back to [startRounds] (the
  /// pre-A11.1 flow every older test scripts).
  final List<Object> resumes = [];

  @override
  Future<GameResume> resumeGame(String gameId) async {
    calls.add('resumeGame');
    if (resumes.isEmpty) {
      return ResumeNoRound(
        GameSummary(
          gameId: gameId,
          status: 'in_progress',
          totalScore: 0,
          roundsPlayed: 0,
          roundCount: 5,
        ),
      );
    }
    return _next(resumes, 'resumeGame') as GameResume;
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

  // ---- A8.3c admin image form ----

  /// `admin_get_image` answer: an [AdminImageDetail] or an error to throw.
  Object adminDetail = makeAdminDetail();
  final List<String> adminGetCalls = [];

  /// The same per image id; [adminDetail] for the rest.
  final Map<String, Object> adminDetails = {};

  /// Gate for `adminGetImage` (keeps the skeleton).
  Completer<void>? adminGetGate;

  /// Scripted failure of create / update (thrown as is); null = success.
  Object? adminWriteError;
  final List<({String uploadId, Map<String, Object?> fields})> adminCreates =
      [];
  final List<
    ({String id, int revision, Map<String, Object?>? fields, String? uploadId})
  >
  adminUpdates = [];

  @override
  Future<AdminImageDetail> adminGetImage(String imageId) async {
    calls.add('adminGetImage');
    adminGetCalls.add(imageId);
    final gate = adminGetGate;
    if (gate != null) await gate.future;
    final v = adminDetails[imageId] ?? adminDetail;
    if (v is AdminImageDetail) return v;
    throw v;
  }

  @override
  Future<AdminImageDetail> adminCreateImage({
    required String uploadId,
    required AdminImageFields fields,
  }) async {
    calls.add('adminCreateImage');
    adminCreates.add((uploadId: uploadId, fields: fields.toJson()));
    final e = adminWriteError;
    if (e != null) throw e;
    final f = fields.toJson();
    final answer = mergeAnswerJson(null, f);
    // The page of the new image reads what was just created.
    return adminDetail = makeAdminDetail(
      id: '99999999-9999-4999-8999-999999999999',
      revision: 1,
      kind: f['kind'] as String,
      eraId: f['era_id'] as String,
      regionId: f['region_id'] as String,
      countryCode: f['country_code'] as String,
      title: f['internal_title'] as String,
      withAnswer: answer != null,
      answerJson: answer,
      aiChecks: _checksOf(f, null),
      hints: (f['hints'] as List?)?.cast<Object>(),
    );
  }

  @override
  Future<AdminImageDetail> adminUpdateImage(
    String imageId, {
    required int revision,
    AdminImageFields? fields,
    String? uploadId,
  }) async {
    calls.add('adminUpdateImage');
    adminUpdates.add((
      id: imageId,
      revision: revision,
      fields: fields?.toJson(),
      uploadId: uploadId,
    ));
    final e = adminWriteError;
    if (e != null) throw e;
    final base = adminDetail as AdminImageDetail;
    final f = fields?.toJson() ?? const <String, Object?>{};
    final a = base.answer;
    final answer = mergeAnswerJson(a == null ? null : answerToJson(a), f);
    return makeAdminDetail(
      id: imageId,
      revision: revision + 1,
      status: base.status,
      kind: (f['kind'] ?? base.kind) as String,
      eraId: (f['era_id'] ?? base.eraId) as String,
      regionId: (f['region_id'] ?? base.regionId) as String,
      countryCode: (f['country_code'] ?? base.countryCode) as String,
      title: (f['internal_title'] ?? base.internalTitle) as String,
      withAnswer: answer != null,
      answerJson: answer,
      aiChecks: _checksOf(f, base.aiChecks),
      hints: f.containsKey('hints')
          ? (f['hints'] as List).cast<Object>()
          : [
              for (final h in base.hints)
                {
                  'position': h.position,
                  'title_tr': h.titleTr,
                  'title_en': h.titleEn,
                  'body_tr': h.bodyTr,
                  'body_en': h.bodyEn,
                },
            ],
    );
  }

  /// Scripted failure of `adminSetImageStatus`; null = success.
  Object? adminSetStatusError;

  /// The same per image id (bulk publish, R1).
  final Map<String, Object> adminSetStatusErrors = {};

  /// Holds `adminSetImageStatus` until completed.
  Completer<void>? adminSetStatusGate;
  final List<({String id, int revision, String status})> adminSetStatusCalls =
      [];

  @override
  Future<AdminImageDetail> adminSetImageStatus(
    String imageId, {
    required int revision,
    required String status,
  }) async {
    calls.add('adminSetImageStatus');
    adminSetStatusCalls.add((id: imageId, revision: revision, status: status));
    final gate = adminSetStatusGate;
    if (gate != null) await gate.future;
    final e = adminSetStatusErrors[imageId] ?? adminSetStatusError;
    if (e != null) throw e;
    final base = adminDetail as AdminImageDetail;
    final a = base.answer;
    return adminDetail = makeAdminDetail(
      id: imageId,
      revision: revision + 1,
      status: status == 'archived' ? 'draft' : status,
      archived: status == 'archived',
      kind: base.kind,
      eraId: base.eraId,
      regionId: base.regionId,
      countryCode: base.countryCode,
      title: base.internalTitle,
      withAnswer: a != null,
      answerJson: a == null ? null : answerToJson(a),
      aiChecks: _checksOf(const {}, base.aiChecks),
      width: base.width,
      height: base.height,
      hints: [
        for (final h in base.hints)
          {
            'position': h.position,
            'title_tr': h.titleTr,
            'title_en': h.titleEn,
            'body_tr': h.bodyTr,
            'body_en': h.bodyEn,
          },
      ],
    );
  }

  // ---- A8.5 draft delete ----

  /// Scripted `adminDeleteDraftImages` failure; null = success.
  Object? adminDeleteError;

  /// Builds the answer from the ids; default: every id is deleted.
  AdminDeleteResult Function(List<String> ids)? adminDeleteResult;
  final List<List<String>> adminDeleteCalls = [];

  /// When set, `adminDeleteDraftImages` waits for it.
  Completer<void>? adminDeleteGate;

  @override
  Future<AdminDeleteResult> adminDeleteDraftImages(
    List<String> imageIds,
  ) async {
    calls.add('adminDeleteDraftImages');
    adminDeleteCalls.add(List.of(imageIds));
    final gate = adminDeleteGate;
    if (gate != null) await gate.future;
    final e = adminDeleteError;
    if (e != null) throw e;
    final build = adminDeleteResult;
    return build != null
        ? build(imageIds)
        : AdminDeleteResult(
            deleted: List.of(imageIds),
            skipped: const [],
            cleanupPending: imageIds.length,
          );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');

  // ---- A7.3 profile ----

  /// `get_profile_overview` answer (a [ProfileOverview] or a [GameError]).
  Object overview = makeOverview();
  int overviewCalls = 0;

  /// When set, `exportMyData` waits for it (a slow download).
  Completer<void>? exportGate;

  /// When set, `getProfileOverview` waits for it (keeps the skeleton).
  Completer<void>? overviewGate;

  final List<String> savedNames = [];

  /// Scripted `setProfile` failure (a [GameError]); null = success.
  Object? nameError;

  /// `export_my_data` document (or a [GameError] via [exportError]).
  Map<String, dynamic> exportData = {
    'version': 1,
    'account': {'email': 'eren@example.com'},
  };
  Object? exportError;

  int deleteCalls = 0;

  /// Scripted `deleteMyAccount` failure (a [GameError]); null = success.
  Object? deleteError;

  /// When set, `deleteMyAccount` waits for it.
  Completer<void>? deleteGate;

  final List<String> savedLocales = [];

  @override
  Future<ProfileOverview> getProfileOverview() async {
    calls.add('getProfileOverview');
    overviewCalls++;
    final gate = overviewGate;
    if (gate != null) await gate.future;
    final v = overview;
    if (v is GameError) throw v;
    return v as ProfileOverview;
  }

  @override
  Future<Map<String, dynamic>> exportMyData() async {
    calls.add('exportMyData');
    await exportGate?.future;
    final e = exportError;
    if (e is GameError) throw e;
    return exportData;
  }

  /// `get_admin_status` answer: an [AdminStatus] or a [GameError]. Tests
  /// change it to play "another user".
  Object adminStatus = AdminStatus.none;
  int adminStatusCalls = 0;

  /// When set, `getAdminStatus` waits for it.
  Completer<void>? adminStatusGate;

  /// Builds the `admin_list_images` page, or null for a default one.
  AdminImagePage Function(int limit, int offset)? adminPageBuilder;

  /// Scripted `adminListImages` failure ([GameError]); null = success.
  Object? adminImagesError;
  final List<({int limit, int offset})> adminImageRequests = [];

  /// Every `adminListImages` call with its filters (A8.2).
  final List<AdminImageQuery> adminImageQueries = [];

  /// Builds the page from the full request (filters included); wins over
  /// [adminPageBuilder].
  AdminImagePage Function(AdminImageQuery query)? adminPageFor;

  /// `admin_pool_stats` answer: an [AdminPoolStats] or a [GameError].
  Object adminStats = const AdminPoolStats(
    published: 20,
    inReview: 5,
    draft: 12,
    target: 300,
    dailyScheduledDays: 7,
  );
  int adminStatsCalls = 0;

  /// When set, `adminPoolStats` waits for it.
  Completer<void>? adminStatsGate;

  /// When set, `adminListImages` waits for it.
  Completer<void>? adminImagesGate;

  @override
  Future<AdminStatus> getAdminStatus() async {
    calls.add('getAdminStatus');
    adminStatusCalls++;
    final gate = adminStatusGate;
    if (gate != null) await gate.future;
    final v = adminStatus;
    if (v is GameError) throw v;
    return v as AdminStatus;
  }

  @override
  Future<AdminImagePage> adminListImages({
    int limit = 50,
    int offset = 0,
    String? status,
    String? kind,
    String? query,
  }) async {
    calls.add('adminListImages');
    adminImageRequests.add((limit: limit, offset: offset));
    final request = (
      limit: limit,
      offset: offset,
      status: status,
      kind: kind,
      query: query,
    );
    adminImageQueries.add(request);
    final gate = adminImagesGate;
    if (gate != null) await gate.future;
    final e = adminImagesError;
    if (e is GameError) throw e;
    final byQuery = adminPageFor;
    if (byQuery != null) return byQuery(request);
    final build = adminPageBuilder;
    return build != null
        ? build(limit, offset)
        : makeAdminPage(limit: limit, offset: offset);
  }

  @override
  Future<AdminPoolStats> adminPoolStats() async {
    calls.add('adminPoolStats');
    adminStatsCalls++;
    final gate = adminStatsGate;
    if (gate != null) await gate.future;
    final v = adminStats;
    if (v is GameError) throw v;
    return v as AdminPoolStats;
  }

  @override
  Future<void> deleteMyAccount() async {
    calls.add('deleteMyAccount');
    deleteCalls++;
    final gate = deleteGate;
    if (gate != null) await gate.future;
    final e = deleteError;
    if (e is GameError) throw e;
  }

  // ---- A11.0a nickname + avatar ----

  /// `getMyProfile` answer: a [MyProfile], null (no row) or a [GameError].
  /// Default: name chosen (no setup screen).
  Object? myProfile = makeMyProfile();
  int myProfileCalls = 0;

  /// `set_profile` calls in order.
  final List<({String? name, int? avatar})> setProfileCalls = [];

  /// When set, `setProfile` waits for it.
  Completer<void>? setProfileGate;

  /// Scripted `checkNickname` answers by name (default: available).
  final Map<String, NicknameCheck> nicknameChecks = {};
  final List<String> checkCalls = [];

  /// When set, `checkNickname` waits for it.
  Completer<void>? checkGate;

  /// Scripted `checkNickname` failure (a [GameError]).
  Object? checkError;

  @override
  Future<MyProfile?> getMyProfile() async {
    calls.add('getMyProfile');
    myProfileCalls++;
    final p = myProfile;
    if (p is GameError) throw p;
    return p as MyProfile?;
  }

  @override
  Future<ProfileIdentity> setProfile({
    String? displayName,
    int? avatarId,
  }) async {
    calls.add('setProfile');
    setProfileCalls.add((name: displayName, avatar: avatarId));
    final gate = setProfileGate;
    if (gate != null) await gate.future;
    final e = nameError;
    if (e is GameError) throw e;
    if (displayName != null) savedNames.add(displayName);
    final current = myProfile is MyProfile ? myProfile! as MyProfile : null;
    final ov = overview is ProfileOverview ? overview as ProfileOverview : null;
    final name =
        displayName?.trim().replaceAll(RegExp(' {2,}'), ' ') ??
        current?.displayName ??
        ov?.displayName ??
        'Kâşif0001';
    final avatar = avatarId ?? current?.avatarId ?? ov?.avatarId ?? 1;
    final setAt = current?.nicknameSetAt ?? DateTime.utc(2026, 11, 26);
    final left = ov?.changes?.changesLeft ?? 3;
    final id = ProfileIdentity(
      displayName: name,
      avatarId: avatar,
      nicknameSetAt: setAt,
      changes: NicknameChangeState(changesLeft: left),
    );
    myProfile = MyProfile(
      displayName: name,
      avatarId: avatar,
      nicknameSetAt: setAt,
    );
    if (ov != null) overview = ov.withIdentity(id);
    return id;
  }

  @override
  Future<NicknameCheck> checkNickname(String name) async {
    calls.add('checkNickname');
    checkCalls.add(name);
    final gate = checkGate;
    if (gate != null) await gate.future;
    final e = checkError;
    if (e is GameError) throw e;
    return nicknameChecks[name] ??
        NicknameCheck(available: true, code: null, normalized: name.trim());
  }

  @override
  Future<void> updateProfileLocale(String languageCode) async {
    calls.add('updateProfileLocale');
    savedLocales.add(languageCode);
  }

  // ---- A7.2 merge tickets ----

  /// Value returned by `countOwnGames` (a GameError is thrown instead).
  Object ownGames = 3;

  /// `create_merge_ticket` answers (token String or [GameError]); when empty a
  /// fixed valid token is returned.
  final List<Object> ticketResults = [];
  static final String ticketToken = 'ab' * 32;

  /// `claim_merge_ticket` answers ([MergeResult] or [GameError]); when empty a
  /// result with 2 moved games is returned.
  final List<Object> claimResults = [];
  final List<String> claimedTokens = [];

  /// Runs when `createMergeTicket` is called (order checks against the gateway).
  void Function()? onCreateTicket;

  @override
  Future<int> countOwnGames() async {
    calls.add('countOwnGames');
    final v = ownGames;
    if (v is GameError) throw v;
    return v as int;
  }

  @override
  Future<String> createMergeTicket() async {
    calls.add('createMergeTicket');
    onCreateTicket?.call();
    if (ticketResults.isEmpty) return ticketToken;
    final item = ticketResults.removeAt(0);
    if (item is GameError) throw item;
    return item as String;
  }

  @override
  Future<MergeResult> claimMergeTicket(String token) async {
    calls.add('claimMergeTicket');
    claimedTokens.add(token);
    if (claimResults.isEmpty) {
      return const MergeResult(movedGames: 2, skippedDailyDates: []);
    }
    final item = claimResults.removeAt(0);
    if (item is GameError) throw item;
    return item as MergeResult;
  }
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
  int imageWidth = 1600,
  int imageHeight = 1067,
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
  image: RoundImage(
    storageKey: fakeKey,
    kind: kind,
    width: imageWidth,
    height: imageHeight,
  ),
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
  List<HintCard> allHints = const [],
  RoundStory? story,
  String? locationTr = 'İstanbul',
  String? locationEn = 'Istanbul',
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
      locationLabelTr: locationTr,
      locationLabelEn: locationEn,
      resultTitleTr: titleTr,
      resultTitleEn: titleEn,
      sourceUrl: null,
      author: author,
      license: license,
      aiModel: null,
      aiGeneratedOn: null,
    ),
    game: game ?? makeGame(total: 7000, played: 1),
    allHints: allHints,
    story: story,
  );
}

/// Provider overrides shared by controller and screen tests.
List<Override> guessOverrides({
  required FakeGameApi api,
  required FakeClock clock,
  FakeTicker? ticker,
  int placeRetries = 0,

  /// false: leave `authSnapshotProvider` to a test-supplied gateway.
  bool guestHeader = true,

  /// false: `sessionProvider` runs for real (on a test-supplied gateway).
  bool fakeSession = true,

  /// Tour flag store; default: already seen.
  OnboardingStorage? onboarding,
}) => [
  gameApiProvider.overrideWithValue(api),
  onboardingStorageProvider.overrideWithValue(
    onboarding ?? FakeOnboardingStorage(),
  ),
  placeLookupRetriesProvider.overrideWithValue(placeRetries),
  clockProvider.overrideWithValue(clock.call),
  if (ticker != null) tickSchedulerProvider.overrideWithValue(ticker.scheduler),
  if (fakeSession)
    sessionProvider.overrideWith(
      (ref) async =>
          const SessionInfo(userId: 'user-1234567', isAnonymous: true),
    ),
  // Guests see the "Sign in" button in the top bar (A7.1a).
  if (guestHeader)
    authSnapshotProvider.overrideWith(
      (ref) => Stream.value(
        const AuthSnapshot(userId: 'user-1234567', isAnonymous: true),
      ),
    ),
  imageUrlBuilderProvider.overrideWithValue(
    ImageUrlBuilder('https://img.example.test'),
  ),
];

FinishedRound makeFinishedRound({
  int number = 1,
  String? titleTr = 'Galata Köprüsü',
  String? titleEn = 'Galata Bridge',
  int yearMin = 1905,
  int yearMax = 1905,
  int? guessYear = 1900,
  GeoPoint? guessPoint = const GeoPoint(39, 35),
  int yearScore = 4000,
  int locationScore = 3000,
  int hintPenalty = 0,
  double? yearError = 5,
  double? distanceKm = 303,
  String kind = 'real',
  String storageKey = fakeKey,
  RoundStory? story,
  String? locationTr = 'İstanbul',
  String? locationEn = 'Istanbul',
}) {
  final timedOut = guessYear == null;
  final round = timedOut
      ? 0
      : (yearScore + locationScore - hintPenalty).clamp(0, 10000);
  return FinishedRound(
    roundNumber: number,
    storageKey: storageKey,
    kind: kind,
    yearMin: yearMin,
    yearMax: yearMax,
    answerPoint: const GeoPoint(41, 29),
    locationLabelTr: locationTr,
    locationLabelEn: locationEn,
    titleTr: titleTr,
    titleEn: titleEn,
    guess: timedOut ? null : GuessEcho(year: guessYear, point: guessPoint!),
    timedOut: timedOut,
    yearScore: timedOut ? 0 : yearScore,
    locationScore: timedOut ? 0 : locationScore,
    hintPenalty: hintPenalty,
    roundScore: round,
    yearError: timedOut ? null : yearError,
    distanceKm: timedOut ? null : distanceKm,
    story: story,
  );
}

/// A finished 5-round game; [rounds] defaults to five rounds that add up to
/// [total] (the first four 4000 + 3000 - nothing, the rest is the fifth).
FinishedGame makeFinishedGame({
  int total = 27000,
  bool daily = false,
  String? dailyDate,
  List<FinishedRound>? rounds,
  DateTime? finishedAt,
}) {
  final rs =
      rounds ??
      [
        makeFinishedRound(number: 1, titleTr: 'Birinci', titleEn: 'First'),
        makeFinishedRound(
          number: 2,
          titleTr: 'İkinci',
          titleEn: 'Second',
          yearScore: 5000,
          locationScore: 4900,
        ),
        makeFinishedRound(
          number: 3,
          titleTr: 'Üçüncü',
          titleEn: 'Third',
          yearScore: 100,
          locationScore: 200,
        ),
        makeFinishedRound(number: 4, titleTr: 'Dördüncü', titleEn: 'Fourth'),
        makeFinishedRound(number: 5, titleTr: 'Beşinci', titleEn: 'Fifth'),
      ];
  return FinishedGame(
    gameId: 'g1',
    isDaily: daily,
    dailyDate: daily ? (dailyDate ?? '2026-11-17') : null,
    regionId: null,
    kind: null,
    totalScore: total,
    roundCount: 5,
    finishedAt: finishedAt ?? DateTime.utc(2026, 11, 17, 12),
    rounds: rs,
  );
}

/// A `get_daily_status` answer. [rounds] = scores of the played rounds as
/// (year, location) pairs.
DailyStatus makeDailyStatus({
  DailyState state = DailyState.notStarted,
  List<(int, int)> rounds = const [],
  DateTime? serverNow,
  DateTime? next,
  String date = '2026-11-18',
}) => DailyStatus(
  dailyDate: date,
  state: state,
  totalScore: [for (final r in rounds) r.$1 + r.$2].fold(0, (a, b) => a + b),
  roundCount: 5,
  rounds: [
    for (var i = 0; i < rounds.length; i++)
      DailyRoundResult(
        roundNumber: i + 1,
        yearScore: rounds[i].$1,
        locationScore: rounds[i].$2,
        roundScore: rounds[i].$1 + rounds[i].$2,
        timedOut: false,
      ),
  ],
  nextDailyStartsAt: next ?? DateTime.utc(2026, 11, 18, 21),
  serverNow: serverNow ?? DateTime.utc(2026, 11, 18, 12),
);

/// A [ProfileOverview] with sensible defaults (7 games, a 3-day streak, two
/// eras with data).
/// The own profile row; by default the nickname is already chosen.
MyProfile makeMyProfile({
  String? displayName = 'Ada Lovelace',
  int? avatarId = 3,
  bool needsSetup = false,
}) => MyProfile(
  displayName: displayName,
  avatarId: avatarId,
  nicknameSetAt: needsSetup ? null : DateTime.utc(2026, 3, 14),
);

ProfileOverview makeOverview({
  String? displayName = 'Ada Lovelace',
  int gamesPlayed = 7,
  int? averageScore = 24310,
  int? bestScore = 38200,
  int dailyStreak = 3,
  List<EraAverage>? eras,
  List<RecentGame>? recent,
  int? avatarId = 3,
  int changesLeft = 3,
  DateTime? nextChangeAt,
}) => ProfileOverview(
  displayName: displayName,
  memberSince: DateTime.utc(2026, 3, 14),
  avatarId: avatarId,
  nicknameSetAt: DateTime.utc(2026, 3, 14),
  changes: NicknameChangeState(
    changesLeft: changesLeft,
    nextChangeAt: nextChangeAt,
  ),
  gamesPlayed: gamesPlayed,
  averageScore: averageScore,
  bestScore: bestScore,
  dailyStreak: dailyStreak,
  eras:
      eras ??
      const [
        EraAverage(eraId: 'ancient', averageRoundScore: null, rounds: 0),
        EraAverage(eraId: 'medieval', averageRoundScore: 3100, rounds: 4),
        EraAverage(eraId: 'early_modern', averageRoundScore: null, rounds: 0),
        EraAverage(
          eraId: 'nineteenth_century',
          averageRoundScore: 7400,
          rounds: 6,
        ),
        EraAverage(
          eraId: 'early_twentieth',
          averageRoundScore: 5200,
          rounds: 2,
        ),
        EraAverage(eraId: 'modern', averageRoundScore: null, rounds: 0),
      ],
  recent:
      recent ??
      [
        RecentGame(
          gameId: 'game-daily-1',
          isDaily: true,
          dailyDate: '2026-11-18',
          finishedAt: DateTime.utc(2026, 11, 18, 10),
          totalScore: 31000,
          eraIds: const [],
          regionId: null,
          kind: null,
        ),
        RecentGame(
          gameId: 'game-free-1',
          isDaily: false,
          dailyDate: null,
          finishedAt: DateTime.utc(2026, 11, 17, 9),
          totalScore: 18450,
          eraIds: const ['ancient', 'medieval'],
          regionId: 'europe',
          kind: 'real',
        ),
        RecentGame(
          gameId: 'game-free-2',
          isDaily: false,
          dailyDate: null,
          finishedAt: DateTime.utc(2026, 11, 16, 9),
          totalScore: 22000,
          eraIds: const [],
          regionId: null,
          kind: null,
        ),
      ],
);

AdminImage makeAdminImage({
  String id = 'img-0001',
  String kind = 'real',
  String status = 'published',
  String title = 'Galata Köprüsü, 1905',
  int yearMin = 1903,
  int yearMax = 1907,
  int hints = 3,
  bool withAnswer = true,
  DateTime? archivedAt,
  int revision = 1,
}) => AdminImage(
  id: id,
  revision: revision,
  kind: kind,
  status: status,
  eraId: 'nineteenth_century',
  regionId: 'turkey',
  countryCode: 'TR',
  storageKey: fakeKey,
  width: 1600,
  height: 1066,
  internalTitle: title,
  aiChecks: AdminAiChecks(
    clothing: kind == 'ai',
    architecture: kind == 'ai',
    objectsText: kind == 'ai',
  ),
  createdAt: DateTime.utc(2026, 11, 1),
  updatedAt: DateTime.utc(2026, 11, 2),
  hintCount: hints,
  archivedAt: archivedAt,
  answer: withAnswer
      ? AdminAnswer(
          yearMin: yearMin,
          yearMax: yearMax,
          lat: 41.02,
          lng: 28.97,
          acceptanceRadiusKm: 2,
          locationLabelTr: 'İstanbul',
          locationLabelEn: 'Istanbul',
          resultTitleTr: 'Galata Köprüsü',
          resultTitleEn: 'Galata Bridge',
          sourceUrl: kind == 'real' ? 'https://example.org/a' : null,
          author: kind == 'real' ? 'Yazar' : null,
          license: kind == 'real' ? 'CC0' : null,
          aiModel: kind == 'ai' ? 'model' : null,
          aiPrompt: kind == 'ai' ? 'SECRET PROMPT' : null,
          aiGeneratedOn: kind == 'ai' ? '2026-01-02' : null,
        )
      : null,
);

/// One `adminListImages` request as the fake records it.
typedef AdminImageQuery = ({
  int limit,
  int offset,
  String? status,
  String? kind,
  String? query,
});

/// A page of [count] images out of [total] (defaults: 3 of 3).
AdminImagePage makeAdminPage({
  int total = 3,
  int limit = 50,
  int offset = 0,
  int? count,
}) {
  final n = count ?? (total - offset).clamp(0, limit);
  return AdminImagePage(
    total: total,
    limit: limit,
    offset: offset,
    items: [
      for (var i = 0; i < n; i++)
        makeAdminImage(
          id: 'img-${offset + i + 1}'.padRight(8, '0'),
          kind: (offset + i) % 3 == 2 ? 'ai' : 'real',
          status: (offset + i) == 3 ? 'draft' : 'published',
          title: 'Görsel ${offset + i + 1}',
          withAnswer: (offset + i) != 3,
          hints: (offset + i) == 3 ? 0 : 3,
        ),
    ],
  );
}

/// An `admin_get_image` answer (A8.3c tests).
AdminImageDetail makeAdminDetail({
  String id = '83000000-0000-4000-8000-0000000000aa',
  int revision = 3,
  String status = 'draft',
  String kind = 'real',
  String eraId = 'nineteenth_century',
  String regionId = 'turkey',
  String countryCode = 'TR',
  String title = 'Galata Köprüsü',
  bool withAnswer = true,
  bool inUse = false,
  bool archived = false,
  bool dailyLocked = false,
  List<String> publishProblems = const [],
  int width = 1600,
  int height = 1067,
  Map<String, Object?>? answerJson,
  Map<String, bool>? aiChecks,
  List<Object>? hints,
}) => AdminImageDetail.fromJson({
  'id': id,
  'kind': kind,
  'status': status,
  'archived_at': archived ? '2026-11-24T11:00:00+00:00' : null,
  'revision': revision,
  'era_id': eraId,
  'region_id': regionId,
  'country_code': countryCode,
  'storage_key': fakeKey,
  'width': width,
  'height': height,
  'internal_title': title,
  'ai_checks':
      aiChecks ??
      {'clothing': false, 'architecture': false, 'objects_text': false},
  'created_at': '2026-11-24T10:00:00+00:00',
  'updated_at': '2026-11-24T10:05:00+00:00',
  'in_use': inUse,
  'daily_locked': dailyLocked,
  'publish_problems': publishProblems,
  'answer':
      answerJson ??
      (withAnswer
          ? {
              'year_min': 1881,
              'year_max': 1885,
              'lat': 41.01,
              'lng': 28.97,
              'acceptance_radius_km': 3.5,
              'location_label_tr': 'Yer',
              'location_label_en': 'Place',
              'result_title_tr': 'Başlık',
              'result_title_en': 'Title',
              'source_url': 'https://example.org/x',
              'author': 'Yazar',
              'license': 'CC0 1.0',
              'source_name': 'Arşiv',
              'ai_model': null,
              'ai_prompt': null,
              'ai_generated_on': null,
              'story_tr': null,
              'story_en': null,
              'story_source_url': null,
              'theme_tags': <String>[],
            }
          : null),
  'hints': [
    for (var i = 0; i < (hints?.length ?? 0); i++)
      {...(hints![i] as Map<String, Object?>), 'position': i + 1},
  ],
});

/// The AI check flags after a write of [f] (keys `ai_check_*`) over [before].
Map<String, bool> _checksOf(Map<String, Object?> f, AdminAiChecks? before) => {
  'clothing': (f['ai_check_clothing'] as bool?) ?? before?.clothing ?? false,
  'architecture':
      (f['ai_check_architecture'] as bool?) ?? before?.architecture ?? false,
  'objects_text':
      (f['ai_check_objects_text'] as bool?) ?? before?.objectsText ?? false,
};

const Set<String> _answerKeys = {
  'year_min',
  'year_max',
  'lat',
  'lng',
  'acceptance_radius_km',
  'location_label_tr',
  'location_label_en',
  'result_title_tr',
  'result_title_en',
  'source_url',
  'author',
  'license',
  'source_name',
  'ai_model',
  'ai_prompt',
  'ai_generated_on',
  'story_tr',
  'story_en',
  'story_source_url',
  'theme_tags',
};

/// The answer as the server returns it: [base] (null = no row yet) with the
/// answer keys of [fields] on top. Null when there is no row and none given.
Map<String, Object?>? mergeAnswerJson(
  Map<String, Object?>? base,
  Map<String, Object?> fields,
) {
  final given = fields.keys.where(_answerKeys.contains);
  if (base == null && given.isEmpty) return null;
  final out = <String, Object?>{
    for (final k in _answerKeys) k: null,
    'theme_tags': <String>[],
    ...?base,
  };
  for (final k in given) {
    out[k] = fields[k];
  }
  return out;
}

Map<String, Object?> answerToJson(AdminAnswer a) => {
  'year_min': a.yearMin,
  'year_max': a.yearMax,
  'lat': a.lat,
  'lng': a.lng,
  'acceptance_radius_km': a.acceptanceRadiusKm,
  'location_label_tr': a.locationLabelTr,
  'location_label_en': a.locationLabelEn,
  'result_title_tr': a.resultTitleTr,
  'result_title_en': a.resultTitleEn,
  'source_url': a.sourceUrl,
  'author': a.author,
  'license': a.license,
  'source_name': a.sourceName,
  'ai_model': a.aiModel,
  'ai_prompt': a.aiPrompt,
  'ai_generated_on': a.aiGeneratedOn,
  'story_tr': a.storyTr,
  'story_en': a.storyEn,
  'story_source_url': a.storySourceUrl,
  'theme_tags': a.themeTags,
};
