import '../json_reader.dart';

/// `get_admin_status` (A8.1): what the UI may know about the caller's admin
/// standing. Only used for the menu and for redirects; the server decides.
class AdminStatus {
  const AdminStatus({
    required this.isAdmin,
    required this.mfaEnrolled,
    required this.aal,
  });

  factory AdminStatus.fromJson(Object? json) {
    final r = JsonReader.root(json);
    return AdminStatus(
      isAdmin: r.boolean('is_admin'),
      mfaEnrolled: r.boolean('mfa_enrolled'),
      aal: r.optString('aal'),
    );
  }

  /// Nobody special (guest, signed out, or no admin request was made).
  static const AdminStatus none = AdminStatus(
    isAdmin: false,
    mfaEnrolled: false,
    aal: null,
  );

  final bool isAdmin;
  final bool mfaEnrolled;

  /// `aal1` | `aal2` | null (no claim).
  final String? aal;

  bool get isAal2 => aal == 'aal2';
}

/// An image's AI review flags (A8.1).
class AdminAiChecks {
  const AdminAiChecks({
    required this.clothing,
    required this.architecture,
    required this.objectsText,
  });

  factory AdminAiChecks.fromJson(JsonReader r) => AdminAiChecks(
    clothing: r.boolean('clothing'),
    architecture: r.boolean('architecture'),
    objectsText: r.boolean('objects_text'),
  );

  final bool clothing;
  final bool architecture;
  final bool objectsText;
}

/// The SECRET answer of an image as admins see it. Never logged: [toString]
/// is not overridden on purpose to carry no value, and nothing prints it.
class AdminAnswer {
  const AdminAnswer({
    required this.yearMin,
    required this.yearMax,
    required this.lat,
    required this.lng,
    required this.acceptanceRadiusKm,
    required this.locationLabelTr,
    required this.locationLabelEn,
    required this.resultTitleTr,
    required this.resultTitleEn,
    required this.sourceUrl,
    required this.author,
    required this.license,
    required this.aiModel,
    required this.aiPrompt,
    required this.aiGeneratedOn,
    this.sourceName,
    this.storyTr,
    this.storyEn,
    this.storySourceUrl,
    this.themeTags = const [],
  });

  factory AdminAnswer.fromJson(JsonReader r) => AdminAnswer(
    yearMin: r.integer('year_min'),
    yearMax: r.integer('year_max'),
    lat: r.number('lat'),
    lng: r.number('lng'),
    acceptanceRadiusKm: r.number('acceptance_radius_km'),
    locationLabelTr: r.string('location_label_tr'),
    locationLabelEn: r.string('location_label_en'),
    resultTitleTr: r.string('result_title_tr'),
    resultTitleEn: r.string('result_title_en'),
    sourceUrl: r.optString('source_url'),
    author: r.optString('author'),
    license: r.optString('license'),
    aiModel: r.optString('ai_model'),
    aiPrompt: r.optString('ai_prompt'),
    aiGeneratedOn: r.optString('ai_generated_on'),
    // A8.3: only `admin_get_image` and the write RPCs send these.
    sourceName: r.optString('source_name'),
    storyTr: r.optString('story_tr'),
    storyEn: r.optString('story_en'),
    storySourceUrl: r.optString('story_source_url'),
    themeTags: r.strings('theme_tags'),
  );

  final int yearMin;
  final int yearMax;
  final double lat;
  final double lng;
  final double acceptanceRadiusKm;
  final String locationLabelTr;
  final String locationLabelEn;
  final String resultTitleTr;
  final String resultTitleEn;
  final String? sourceUrl;
  final String? author;
  final String? license;
  final String? aiModel;
  final String? aiPrompt;
  final String? aiGeneratedOn;

  /// A8.3: name of the source archive (optional).
  final String? sourceName;

  /// A8.3: the after-round story (Turkish required to publish).
  final String? storyTr;
  final String? storyEn;
  final String? storySourceUrl;

  /// A8.3: lower-case slugs (may hint at the answer: secret).
  final List<String> themeTags;

  String resultTitleFor(String languageCode) =>
      languageCode == 'tr' ? resultTitleTr : resultTitleEn;
}

/// One row of `admin_list_images`.
class AdminImage {
  const AdminImage({
    required this.id,
    required this.kind,
    required this.status,
    required this.eraId,
    required this.regionId,
    required this.countryCode,
    required this.storageKey,
    required this.width,
    required this.height,
    required this.internalTitle,
    required this.aiChecks,
    required this.createdAt,
    required this.updatedAt,
    required this.hintCount,
    required this.answer,
    this.archivedAt,
    this.revision = 0,
  });

  factory AdminImage.fromJson(JsonReader r) => AdminImage(
    id: r.string('id'),
    kind: r.string('kind'),
    status: r.string('status'),
    eraId: r.string('era_id'),
    regionId: r.string('region_id'),
    countryCode: r.string('country_code'),
    storageKey: r.string('storage_key'),
    width: r.integer('width'),
    height: r.integer('height'),
    internalTitle: r.string('internal_title'),
    aiChecks: AdminAiChecks.fromJson(r.object('ai_checks')),
    createdAt: r.dateTime('created_at'),
    updatedAt: r.dateTime('updated_at'),
    hintCount: r.integer('hint_count'),
    answer: switch (r.optObject('answer')) {
      final a? => AdminAnswer.fromJson(a),
      null => null,
    },
    archivedAt: r.optDateTime('archived_at'),
    revision: r.optInteger('revision') ?? 0,
  );

  final String id;

  /// `real` | `ai`.
  final String kind;

  /// `draft` | `review` | `published` (an archived image is `draft`).
  final String status;

  /// A8.3: set = archived (never published, out of every pool).
  final DateTime? archivedAt;

  /// A8.3: edit revision (optimistic lock of the admin form).
  final int revision;

  bool get isArchived => archivedAt != null;
  final String eraId;
  final String regionId;
  final String countryCode;
  final String storageKey;
  final int width;
  final int height;
  final String internalTitle;
  final AdminAiChecks aiChecks;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int hintCount;

  /// Null while the image has no answer row (a draft).
  final AdminAnswer? answer;

  bool get isAi => kind == 'ai';
}

/// One image `admin_delete_draft_images` did not delete (A8.5): [code] is
/// `image_not_found`, `image_not_deletable` or `image_in_use`.
class AdminDeleteSkip {
  const AdminDeleteSkip({required this.id, required this.code});

  factory AdminDeleteSkip.fromJson(JsonReader r) =>
      AdminDeleteSkip(id: r.string('id'), code: r.string('code'));

  final String id;
  final String code;
}

/// `admin_delete_draft_images` (A8.5): every image is judged on its own, so a
/// call can delete some and skip others (no error for a refused image).
class AdminDeleteResult {
  const AdminDeleteResult({
    required this.deleted,
    required this.skipped,
    required this.cleanupPending,
  });

  factory AdminDeleteResult.fromJson(Object? json) {
    final r = JsonReader.root(json);
    return AdminDeleteResult(
      deleted: r.strings('deleted'),
      skipped: r.objects('skipped').map(AdminDeleteSkip.fromJson).toList(),
      cleanupPending: r.integer('cleanup_pending'),
    );
  }

  /// Ids that are gone for good.
  final List<String> deleted;
  final List<AdminDeleteSkip> skipped;

  /// R2 keys still queued for removal (the cleanup function takes them).
  final int cleanupPending;
}

/// `admin_pool_stats` (A8.2): numbers only, no image data.
class AdminPoolStats {
  const AdminPoolStats({
    required this.published,
    required this.inReview,
    required this.draft,
    required this.target,
    required this.dailyScheduledDays,
    this.archived = 0,
  });

  factory AdminPoolStats.fromJson(Object? json) {
    final r = JsonReader.root(json);
    return AdminPoolStats(
      published: r.integer('published'),
      inReview: r.integer('in_review'),
      draft: r.integer('draft'),
      target: r.integer('target'),
      dailyScheduledDays: r.integer('daily_scheduled_days'),
      archived: r.optInteger('archived') ?? 0,
    );
  }

  /// A8.3: archived images (counted apart from [draft]).
  final int archived;

  /// Images with status `published`.
  final int published;

  /// Images with status `review`.
  final int inReview;
  final int draft;

  /// Pool size the project aims for (the server says it: 300).
  final int target;

  /// Daily-challenge days from today on that already have a set.
  final int dailyScheduledDays;

  /// Progress towards [target], 0..1.
  double get progress =>
      target <= 0 ? 0 : (published / target).clamp(0.0, 1.0).toDouble();
}

/// `admin_list_images` (A8.1): one page, newest first.
class AdminImagePage {
  const AdminImagePage({
    required this.total,
    required this.limit,
    required this.offset,
    required this.items,
  });

  factory AdminImagePage.fromJson(Object? json) {
    final r = JsonReader.root(json);
    return AdminImagePage(
      total: r.integer('total'),
      limit: r.integer('limit'),
      offset: r.integer('offset'),
      items: [for (final e in r.objects('items')) AdminImage.fromJson(e)],
    );
  }

  final int total;
  final int limit;
  final int offset;
  final List<AdminImage> items;

  bool get hasPrevious => offset > 0;
  bool get hasNext => offset + items.length < total;
}

/// The status values `admin_set_image_status` accepts (A8.3). `draft` also
/// restores an archived image.
abstract final class AdminImageStatus {
  static const draft = 'draft';
  static const review = 'review';
  static const published = 'published';
  static const archived = 'archived';

  static const all = [draft, review, published, archived];
}

/// Why an image may not be published yet (A8.3 `publish_problems` codes).
abstract final class AdminPublishProblem {
  static const archived = 'archived';
  static const answerMissing = 'answer_missing';
  static const hintsMissing = 'hints_missing';
  static const storyMissing = 'story_missing';
  static const resolutionTooLow = 'resolution_too_low';
  static const licenseNotAllowed = 'license_not_allowed';
  static const aiChecksMissing = 'ai_checks_missing';
}

/// One stored hint card (SECRET; admin only).
class AdminHint {
  const AdminHint({
    required this.position,
    required this.titleTr,
    required this.titleEn,
    required this.bodyTr,
    required this.bodyEn,
  });

  factory AdminHint.fromJson(JsonReader r) => AdminHint(
    position: r.integer('position'),
    titleTr: r.string('title_tr'),
    titleEn: r.string('title_en'),
    bodyTr: r.string('body_tr'),
    bodyEn: r.string('body_en'),
  );

  final int position;
  final String titleTr;
  final String titleEn;
  final String bodyTr;
  final String bodyEn;
}

/// `admin_get_image` and the answer of every A8.3 write RPC: one image as
/// the admin form edits it. Holds the SECRET answer: never log it.
class AdminImageDetail {
  const AdminImageDetail({
    required this.id,
    required this.kind,
    required this.status,
    required this.archivedAt,
    required this.revision,
    required this.eraId,
    required this.regionId,
    required this.countryCode,
    required this.storageKey,
    required this.width,
    required this.height,
    required this.internalTitle,
    required this.aiChecks,
    required this.createdAt,
    required this.updatedAt,
    required this.inUse,
    required this.dailyLocked,
    required this.publishProblems,
    required this.answer,
    required this.hints,
  });

  factory AdminImageDetail.fromJson(Object? json) {
    final r = JsonReader.root(json);
    return AdminImageDetail(
      id: r.string('id'),
      kind: r.string('kind'),
      status: r.string('status'),
      archivedAt: r.optDateTime('archived_at'),
      revision: r.integer('revision'),
      eraId: r.string('era_id'),
      regionId: r.string('region_id'),
      countryCode: r.string('country_code'),
      storageKey: r.string('storage_key'),
      width: r.integer('width'),
      height: r.integer('height'),
      internalTitle: r.string('internal_title'),
      aiChecks: AdminAiChecks.fromJson(r.object('ai_checks')),
      createdAt: r.dateTime('created_at'),
      updatedAt: r.dateTime('updated_at'),
      inUse: r.boolean('in_use'),
      dailyLocked: r.boolean('daily_locked'),
      publishProblems: r.strings('publish_problems'),
      answer: switch (r.optObject('answer')) {
        final a? => AdminAnswer.fromJson(a),
        null => null,
      },
      hints: [for (final h in r.objects('hints')) AdminHint.fromJson(h)],
    );
  }

  final String id;
  final String kind;

  /// `draft` | `review` | `published` (an archived image is `draft`).
  final String status;
  final DateTime? archivedAt;

  /// Send it back with the next write (55000 `stale_image` when it moved on).
  final int revision;
  final String eraId;
  final String regionId;
  final String countryCode;
  final String storageKey;
  final int width;
  final int height;
  final String internalTitle;
  final AdminAiChecks aiChecks;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Used in a round: core fields are locked.
  final bool inUse;

  /// In today's or an upcoming daily challenge: it must stay published.
  final bool dailyLocked;

  /// [AdminPublishProblem] codes; empty = publishable.
  final List<String> publishProblems;

  /// Null while the draft has no answer row yet.
  final AdminAnswer? answer;
  final List<AdminHint> hints;

  bool get isArchived => archivedAt != null;
  bool get isPublished => status == AdminImageStatus.published;

  /// Core fields (kind, era, region, years, place, radius, file) cannot change.
  bool get coreLocked => isPublished || inUse;
  bool get canPublish => publishProblems.isEmpty;
}

/// One hint card as the form sends it (position = order in the list).
class AdminHintInput {
  const AdminHintInput({
    required this.titleTr,
    required this.titleEn,
    required this.bodyTr,
    required this.bodyEn,
  });

  final String titleTr;
  final String titleEn;
  final String bodyTr;
  final String bodyEn;

  Map<String, Object?> toJson() => {
    'title_tr': titleTr,
    'title_en': titleEn,
    'body_tr': bodyTr,
    'body_en': bodyEn,
  };
}

/// The `p_fields` object of `admin_create_image` / `admin_update_image`.
/// Only the keys the server accepts can be set (an unknown key would be
/// `22023 invalid_field`). A key that is absent stays unchanged; a key set to
/// null clears an optional field. Values are sent as given: the server
/// validates (the form checks the same rules first).
class AdminImageFields {
  AdminImageFields([Map<String, Object?> values = const {}])
    : values = Map.unmodifiable(values) {
    final unknown = values.keys.where((k) => !keys.contains(k)).toList();
    if (unknown.isNotEmpty) {
      throw ArgumentError.value(unknown, 'values', 'unknown field');
    }
  }

  /// Same list as the server's whitelist (A8.3 migration).
  static const keys = <String>{
    'kind',
    'era_id',
    'region_id',
    'country_code',
    'internal_title',
    'ai_check_clothing',
    'ai_check_architecture',
    'ai_check_objects_text',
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
    'hints',
  };

  /// What a new draft needs at least (else 22023 `required_field_missing`).
  static const draftKeys = <String>{
    'kind',
    'era_id',
    'region_id',
    'country_code',
    'internal_title',
  };

  /// Hint cards in order (0..3); converts them to the wire form.
  static List<Map<String, Object?>> hintsJson(List<AdminHintInput> hints) => [
    for (final h in hints) h.toJson(),
  ];

  final Map<String, Object?> values;

  bool get isEmpty => values.isEmpty;

  Map<String, Object?> toJson() => Map.of(values);
}
