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
  );

  final String id;

  /// `real` | `ai`.
  final String kind;

  /// `draft` | `review` | `published`.
  final String status;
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

/// `admin_pool_stats` (A8.2): numbers only, no image data.
class AdminPoolStats {
  const AdminPoolStats({
    required this.published,
    required this.inReview,
    required this.draft,
    required this.target,
    required this.dailyScheduledDays,
  });

  factory AdminPoolStats.fromJson(Object? json) {
    final r = JsonReader.root(json);
    return AdminPoolStats(
      published: r.integer('published'),
      inReview: r.integer('in_review'),
      draft: r.integer('draft'),
      target: r.integer('target'),
      dailyScheduledDays: r.integer('daily_scheduled_days'),
    );
  }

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
