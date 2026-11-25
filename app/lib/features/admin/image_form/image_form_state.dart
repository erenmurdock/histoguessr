import '../../../core/api/models/admin_models.dart';
import 'license_rules.dart';

/// Which input a server error code belongs to (A8.3c); null = shown at the
/// top of the page.
enum ImageFormField {
  title,
  kind,
  era,
  region,
  country,
  years,
  sourceUrl,
  sourceName,
  author,
  license,
  latitude,
  longitude,
  radius,
  locationLabels,
  resultTitles,
  aiModel,
  aiPrompt,
  aiDate,
  aiChecks,
  hints,
  story,
  storyUrl,
  tags,
}

/// One hint card as typed: both languages (A8.3c-2b). The server wants all
/// four texts of a card (title 1–80, text 1–500).
class HintDraft {
  const HintDraft({
    this.titleTr = '',
    this.titleEn = '',
    this.bodyTr = '',
    this.bodyEn = '',
  });

  final String titleTr;
  final String titleEn;
  final String bodyTr;
  final String bodyEn;

  bool get isEmpty =>
      titleTr.trim().isEmpty &&
      titleEn.trim().isEmpty &&
      bodyTr.trim().isEmpty &&
      bodyEn.trim().isEmpty;

  bool get isFilled =>
      titleTr.trim().isNotEmpty &&
      titleEn.trim().isNotEmpty &&
      bodyTr.trim().isNotEmpty &&
      bodyEn.trim().isNotEmpty;

  bool get tooLong =>
      titleTr.trim().length > hintTitleMax ||
      titleEn.trim().length > hintTitleMax ||
      bodyTr.trim().length > hintBodyMax ||
      bodyEn.trim().length > hintBodyMax;

  HintDraft copyWith({
    String? titleTr,
    String? titleEn,
    String? bodyTr,
    String? bodyEn,
  }) => HintDraft(
    titleTr: titleTr ?? this.titleTr,
    titleEn: titleEn ?? this.titleEn,
    bodyTr: bodyTr ?? this.bodyTr,
    bodyEn: bodyEn ?? this.bodyEn,
  );

  /// Trimmed texts: what is compared and sent.
  AdminHintInput toInput() => AdminHintInput(
    titleTr: titleTr.trim(),
    titleEn: titleEn.trim(),
    bodyTr: bodyTr.trim(),
    bodyEn: bodyEn.trim(),
  );

  @override
  bool operator ==(Object other) =>
      other is HintDraft &&
      titleTr == other.titleTr &&
      titleEn == other.titleEn &&
      bodyTr == other.bodyTr &&
      bodyEn == other.bodyEn;

  @override
  int get hashCode => Object.hash(titleTr, titleEn, bodyTr, bodyEn);
}

const int hintSlots = 3;
const int hintTitleMax = 80;
const int hintBodyMax = 500;
const int storyMax = 2000;
const int tagsMax = 10;
const int aiModelMax = 100;
const int aiPromptMax = 4000;

/// The values of the form as text, the way the inputs hold them (pure Dart).
///
/// Two groups are saved by "Save as draft" (A8.3c-2a): the draft fields
/// (always) and the ANSWER fields (years, place, radius, texts, source, and
/// since A8.3c-2b the AI details, story and tags, plus the hint cards), which
/// the server only writes with a complete answer row. `image_form_answer.dart`
/// decides whether the answer part is complete enough to go along.
class ImageFormValues {
  const ImageFormValues({
    this.kind = 'real',
    this.eraId,
    this.regionId,
    this.countryCode = '',
    this.title = '',
    this.yearMin = '',
    this.yearMax = '',
    this.sourceUrl = '',
    this.sourceName = '',
    this.author = '',
    this.license = '',
    this.lat = '',
    this.lng = '',
    this.radius = '',
    this.locationLabelTr = '',
    this.locationLabelEn = '',
    this.resultTitleTr = '',
    this.resultTitleEn = '',
    this.aiModel = '',
    this.aiPrompt = '',
    this.aiGeneratedOn = '',
    this.aiClothing = false,
    this.aiArchitecture = false,
    this.aiObjectsText = false,
    this.hints = _emptyHints,
    this.storyTr = '',
    this.storyEn = '',
    this.storySourceUrl = '',
    this.tags = const [],
  });

  /// Initial values of an existing image.
  factory ImageFormValues.fromDetail(AdminImageDetail d) {
    final a = d.answer;
    final sorted = [...d.hints]..sort((x, y) => x.position - y.position);
    return ImageFormValues(
      kind: d.kind,
      eraId: d.eraId,
      regionId: d.regionId,
      countryCode: d.countryCode,
      title: d.internalTitle,
      yearMin: a == null ? '' : '${a.yearMin}',
      yearMax: a == null ? '' : '${a.yearMax}',
      sourceUrl: a?.sourceUrl ?? '',
      sourceName: a?.sourceName ?? '',
      author: a?.author ?? '',
      license: a?.license ?? '',
      lat: a == null ? '' : formatNumber(a.lat),
      lng: a == null ? '' : formatNumber(a.lng),
      radius: a == null ? '' : formatNumber(a.acceptanceRadiusKm),
      locationLabelTr: a?.locationLabelTr ?? '',
      locationLabelEn: a?.locationLabelEn ?? '',
      resultTitleTr: a?.resultTitleTr ?? '',
      resultTitleEn: a?.resultTitleEn ?? '',
      aiModel: a?.aiModel ?? '',
      aiPrompt: a?.aiPrompt ?? '',
      aiGeneratedOn: a?.aiGeneratedOn ?? '',
      aiClothing: d.aiChecks.clothing,
      aiArchitecture: d.aiChecks.architecture,
      aiObjectsText: d.aiChecks.objectsText,
      hints: [
        for (var i = 0; i < hintSlots; i++)
          i < sorted.length
              ? HintDraft(
                  titleTr: sorted[i].titleTr,
                  titleEn: sorted[i].titleEn,
                  bodyTr: sorted[i].bodyTr,
                  bodyEn: sorted[i].bodyEn,
                )
              : const HintDraft(),
      ],
      storyTr: a?.storyTr ?? '',
      storyEn: a?.storyEn ?? '',
      storySourceUrl: a?.storySourceUrl ?? '',
      tags: List.unmodifiable(a?.themeTags ?? const <String>[]),
    );
  }

  final String kind;
  final String? eraId;
  final String? regionId;
  final String countryCode;
  final String title;
  final String yearMin;
  final String yearMax;
  final String sourceUrl;
  final String sourceName;
  final String author;
  final String license;
  final String lat;
  final String lng;
  final String radius;
  final String locationLabelTr;
  final String locationLabelEn;
  final String resultTitleTr;
  final String resultTitleEn;

  /// AI details (A8.3c-2b); `aiGeneratedOn` is an ISO day `YYYY-MM-DD`.
  final String aiModel;
  final String aiPrompt;
  final String aiGeneratedOn;

  /// "Historical check" boxes (columns of `images`, not of the answer row).
  final bool aiClothing;
  final bool aiArchitecture;
  final bool aiObjectsText;

  /// Always [hintSlots] cards (empty ones are not sent).
  final List<HintDraft> hints;
  final String storyTr;
  final String storyEn;
  final String storySourceUrl;
  final List<String> tags;

  bool get isAi => kind == 'ai';

  ImageFormValues copyWith({
    String? kind,
    Object? eraId = _keep,
    Object? regionId = _keep,
    String? countryCode,
    String? title,
    String? yearMin,
    String? yearMax,
    String? sourceUrl,
    String? sourceName,
    String? author,
    String? license,
    String? lat,
    String? lng,
    String? radius,
    String? locationLabelTr,
    String? locationLabelEn,
    String? resultTitleTr,
    String? resultTitleEn,
    String? aiModel,
    String? aiPrompt,
    String? aiGeneratedOn,
    bool? aiClothing,
    bool? aiArchitecture,
    bool? aiObjectsText,
    List<HintDraft>? hints,
    String? storyTr,
    String? storyEn,
    String? storySourceUrl,
    List<String>? tags,
  }) => ImageFormValues(
    kind: kind ?? this.kind,
    eraId: identical(eraId, _keep) ? this.eraId : eraId as String?,
    regionId: identical(regionId, _keep) ? this.regionId : regionId as String?,
    countryCode: countryCode ?? this.countryCode,
    title: title ?? this.title,
    yearMin: yearMin ?? this.yearMin,
    yearMax: yearMax ?? this.yearMax,
    sourceUrl: sourceUrl ?? this.sourceUrl,
    sourceName: sourceName ?? this.sourceName,
    author: author ?? this.author,
    license: license ?? this.license,
    lat: lat ?? this.lat,
    lng: lng ?? this.lng,
    radius: radius ?? this.radius,
    locationLabelTr: locationLabelTr ?? this.locationLabelTr,
    locationLabelEn: locationLabelEn ?? this.locationLabelEn,
    resultTitleTr: resultTitleTr ?? this.resultTitleTr,
    resultTitleEn: resultTitleEn ?? this.resultTitleEn,
    aiModel: aiModel ?? this.aiModel,
    aiPrompt: aiPrompt ?? this.aiPrompt,
    aiGeneratedOn: aiGeneratedOn ?? this.aiGeneratedOn,
    aiClothing: aiClothing ?? this.aiClothing,
    aiArchitecture: aiArchitecture ?? this.aiArchitecture,
    aiObjectsText: aiObjectsText ?? this.aiObjectsText,
    hints: hints ?? this.hints,
    storyTr: storyTr ?? this.storyTr,
    storyEn: storyEn ?? this.storyEn,
    storySourceUrl: storySourceUrl ?? this.storySourceUrl,
    tags: tags ?? this.tags,
  );

  /// These values with the ANSWER fields of [o] (years, place, radius, texts,
  /// source, AI details, hints, story, tags): what stays in the form when the
  /// answer was not sent. The check boxes are draft fields and are saved.
  ImageFormValues withAnswerOf(ImageFormValues o) => copyWith(
    yearMin: o.yearMin,
    yearMax: o.yearMax,
    sourceUrl: o.sourceUrl,
    sourceName: o.sourceName,
    author: o.author,
    license: o.license,
    lat: o.lat,
    lng: o.lng,
    radius: o.radius,
    locationLabelTr: o.locationLabelTr,
    locationLabelEn: o.locationLabelEn,
    resultTitleTr: o.resultTitleTr,
    resultTitleEn: o.resultTitleEn,
    aiModel: o.aiModel,
    aiPrompt: o.aiPrompt,
    aiGeneratedOn: o.aiGeneratedOn,
    hints: o.hints,
    storyTr: o.storyTr,
    storyEn: o.storyEn,
    storySourceUrl: o.storySourceUrl,
    tags: o.tags,
  );

  /// The answer fields as the server key -> value, normalised for comparing
  /// and sending: numbers parsed (the raw text when it is not a number),
  /// texts trimmed, an empty optional field = null, tags as a list. Real
  /// photos carry the source fields and null AI fields (so a switch from AI
  /// clears them); AI images carry the AI fields and no source fields.
  Map<String, Object?> get answerView {
    Object? text(String raw) {
      final t = raw.trim();
      return t.isEmpty ? null : t;
    }

    Object? number(String raw) => parseDecimal(raw) ?? text(raw);
    Object? year(String raw) {
      final t = raw.trim();
      return t.isEmpty ? null : (parseYear(raw) ?? t);
    }

    return {
      'year_min': year(yearMin),
      'year_max': year(yearMax),
      'lat': number(lat),
      'lng': number(lng),
      'acceptance_radius_km': number(radius),
      'location_label_tr': text(locationLabelTr),
      'location_label_en': text(locationLabelEn),
      'result_title_tr': text(resultTitleTr),
      'result_title_en': text(resultTitleEn),
      'ai_model': isAi ? text(aiModel) : null,
      'ai_prompt': isAi ? text(aiPrompt) : null,
      'ai_generated_on': isAi ? text(aiGeneratedOn) : null,
      'story_tr': text(storyTr),
      'story_en': text(storyEn),
      'story_source_url': text(storySourceUrl),
      'theme_tags': List<String>.of(tags),
      if (!isAi) ...{
        'source_name': text(sourceName),
        'source_url': text(sourceUrl),
        'author': text(author),
        'license': text(license),
      },
    };
  }

  /// The answer keys whose value differs from [base].
  Map<String, Object?> answerChanges(ImageFormValues base) {
    final before = base.answerView;
    return {
      for (final e in answerView.entries)
        if (!before.containsKey(e.key) || !_same(before[e.key], e.value))
          e.key: e.value,
    };
  }

  /// The hint cards that would be stored (filled ones only, in order).
  List<AdminHintInput> get hintInputs => [
    for (final h in hints)
      if (h.isFilled) h.toInput(),
  ];

  /// True when the hint cards differ from [base] (compared as typed, trimmed).
  bool hintsDiffer(ImageFormValues base) {
    List<HintDraft> kept(ImageFormValues v) => [
      for (final h in v.hints)
        if (!h.isEmpty)
          HintDraft(
            titleTr: h.titleTr.trim(),
            titleEn: h.titleEn.trim(),
            bodyTr: h.bodyTr.trim(),
            bodyEn: h.bodyEn.trim(),
          ),
    ];
    return !_listEq(kept(this), kept(base));
  }

  Map<String, bool> get _checks => {
    'ai_check_clothing': aiClothing,
    'ai_check_architecture': aiArchitecture,
    'ai_check_objects_text': aiObjectsText,
  };

  /// The five fields `admin_create_image` needs and "Save as draft" sends.
  Map<String, Object?> get _draftMap => {
    'kind': kind,
    'era_id': eraId,
    'region_id': regionId,
    'country_code': countryCode.trim(),
    'internal_title': title.trim(),
  };

  /// What a NEW draft sends: every draft key (the AI check boxes only for AI
  /// images; a real photo cannot carry them).
  AdminImageFields draftFields() =>
      AdminImageFields({..._draftMap, if (isAi) ..._checks});

  /// What an update sends: only the draft keys that differ from [base] (the
  /// check boxes: AI images send their changes; a real photo that was an AI
  /// image with ticks clears them). Null when nothing changed.
  AdminImageFields? draftChanges(ImageFormValues base) {
    final now = _draftMap;
    final before = base._draftMap;
    final changed = <String, Object?>{
      for (final e in now.entries)
        if (e.value != before[e.key]) e.key: e.value,
    };
    if (isAi) {
      final was = base._checks;
      for (final e in _checks.entries) {
        if (e.value != was[e.key]) changed[e.key] = e.value;
      }
    } else if (base._checks.values.any((v) => v)) {
      for (final k in base._checks.keys) {
        changed[k] = false;
      }
    }
    return changed.isEmpty ? null : AdminImageFields(changed);
  }

  /// True when a draft field (the ones that are saved) differs from [base].
  bool draftDiffers(ImageFormValues base) => draftChanges(base) != null;

  /// True when any field differs from [base].
  bool differs(ImageFormValues base) =>
      draftDiffers(base) || answerChanges(base).isNotEmpty || hintsDiffer(base);

  @override
  bool operator ==(Object other) =>
      other is ImageFormValues &&
      kind == other.kind &&
      eraId == other.eraId &&
      regionId == other.regionId &&
      countryCode == other.countryCode &&
      title == other.title &&
      yearMin == other.yearMin &&
      yearMax == other.yearMax &&
      sourceUrl == other.sourceUrl &&
      sourceName == other.sourceName &&
      author == other.author &&
      license == other.license &&
      lat == other.lat &&
      lng == other.lng &&
      radius == other.radius &&
      locationLabelTr == other.locationLabelTr &&
      locationLabelEn == other.locationLabelEn &&
      resultTitleTr == other.resultTitleTr &&
      resultTitleEn == other.resultTitleEn &&
      aiModel == other.aiModel &&
      aiPrompt == other.aiPrompt &&
      aiGeneratedOn == other.aiGeneratedOn &&
      aiClothing == other.aiClothing &&
      aiArchitecture == other.aiArchitecture &&
      aiObjectsText == other.aiObjectsText &&
      _listEq(hints, other.hints) &&
      storyTr == other.storyTr &&
      storyEn == other.storyEn &&
      storySourceUrl == other.storySourceUrl &&
      _listEq(tags, other.tags);

  @override
  int get hashCode => Object.hashAll([
    kind,
    eraId,
    regionId,
    countryCode,
    title,
    yearMin,
    yearMax,
    sourceUrl,
    sourceName,
    author,
    license,
    lat,
    lng,
    radius,
    locationLabelTr,
    locationLabelEn,
    resultTitleTr,
    resultTitleEn,
    aiModel,
    aiPrompt,
    aiGeneratedOn,
    aiClothing,
    aiArchitecture,
    aiObjectsText,
    Object.hashAll(hints),
    storyTr,
    storyEn,
    storySourceUrl,
    Object.hashAll(tags),
  ]);
}

const List<HintDraft> _emptyHints = [HintDraft(), HintDraft(), HintDraft()];

bool _listEq(List<Object?> a, List<Object?> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _same(Object? a, Object? b) =>
    a is List && b is List ? _listEq(a, b) : a == b;

const Object _keep = Object();

/// A help message per problem (the screen turns it into text). Only help for
/// the person typing; the server decides.
enum ImageFormIssue {
  titleRequired,
  titleTooLong,
  eraRequired,
  regionRequired,
  countryFormat,
  countryRegion,
  yearNotNumber,
  yearRange,
  yearOrder,
  urlFormat,
  tooLong,
  coordinateNotNumber,
  latitudeRange,
  longitudeRange,
  radiusNotNumber,
  radiusRange,
  answerRequired,
  aiDateFormat,
  aiDateRange,
  storyNeedsTr,
  hintIncomplete,
  hintGap,
  tagsTooMany,
  licenseNotAllowed,
}

/// Help checks mirroring the server rules (A8.3a): never a replacement.
Map<ImageFormField, ImageFormIssue> checkImageForm(ImageFormValues v) {
  final out = <ImageFormField, ImageFormIssue>{};
  final title = v.title.trim();
  if (title.isEmpty) {
    out[ImageFormField.title] = ImageFormIssue.titleRequired;
  } else if (title.length > 200) {
    out[ImageFormField.title] = ImageFormIssue.titleTooLong;
  }
  if (v.eraId == null) out[ImageFormField.era] = ImageFormIssue.eraRequired;
  if (v.regionId == null) {
    out[ImageFormField.region] = ImageFormIssue.regionRequired;
  }
  final country = v.countryCode.trim();
  if (!RegExp(r'^[A-Z]{2}$').hasMatch(country)) {
    out[ImageFormField.country] = ImageFormIssue.countryFormat;
  } else if (country == 'TR' && v.regionId != null && v.regionId != 'turkey') {
    // A TR image belongs to the Turkey region (the server also checks).
    out[ImageFormField.country] = ImageFormIssue.countryRegion;
  }

  final min = _year(v.yearMin);
  final max = _year(v.yearMax);
  if (min == _bad || max == _bad) {
    out[ImageFormField.years] = ImageFormIssue.yearNotNumber;
  } else if ((min != null && (min < -9999 || min > 2100)) ||
      (max != null && (max < -9999 || max > 2100))) {
    out[ImageFormField.years] = ImageFormIssue.yearRange;
  } else if (min != null && max != null && min > max) {
    out[ImageFormField.years] = ImageFormIssue.yearOrder;
  }

  final url = v.sourceUrl.trim();
  if (url.isNotEmpty) {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty) {
      out[ImageFormField.sourceUrl] = ImageFormIssue.urlFormat;
    } else if (url.length > 2000) {
      out[ImageFormField.sourceUrl] = ImageFormIssue.tooLong;
    }
  }
  if (v.sourceName.trim().length > 200) {
    out[ImageFormField.sourceName] = ImageFormIssue.tooLong;
  }
  if (v.author.trim().length > 300) {
    out[ImageFormField.author] = ImageFormIssue.tooLong;
  }
  if (v.license.trim().length > 100) {
    out[ImageFormField.license] = ImageFormIssue.tooLong;
  } else if (!v.isAi &&
      v.license.trim().isNotEmpty &&
      !licenseAllowed(v.license)) {
    // Same whitelist as the server (A8.4); AI images carry no licence.
    out[ImageFormField.license] = ImageFormIssue.licenseNotAllowed;
  }

  final lat = v.lat.trim();
  if (lat.isNotEmpty) {
    final d = parseDecimal(lat);
    if (d == null) {
      out[ImageFormField.latitude] = ImageFormIssue.coordinateNotNumber;
    } else if (d < -90 || d > 90) {
      out[ImageFormField.latitude] = ImageFormIssue.latitudeRange;
    }
  }
  final lng = v.lng.trim();
  if (lng.isNotEmpty) {
    final d = parseDecimal(lng);
    if (d == null) {
      out[ImageFormField.longitude] = ImageFormIssue.coordinateNotNumber;
    } else if (d < -180 || d > 180) {
      out[ImageFormField.longitude] = ImageFormIssue.longitudeRange;
    }
  }
  final radius = v.radius.trim();
  if (radius.isNotEmpty) {
    final d = parseDecimal(radius);
    if (d == null) {
      out[ImageFormField.radius] = ImageFormIssue.radiusNotNumber;
    } else if (d <= 0 || d > maxRadiusKm) {
      out[ImageFormField.radius] = ImageFormIssue.radiusRange;
    }
  }
  if (v.isAi) {
    if (v.aiModel.trim().length > aiModelMax) {
      out[ImageFormField.aiModel] = ImageFormIssue.tooLong;
    }
    if (v.aiPrompt.trim().length > aiPromptMax) {
      out[ImageFormField.aiPrompt] = ImageFormIssue.tooLong;
    }
    final date = v.aiGeneratedOn.trim();
    if (date.isNotEmpty) {
      final d = parseIsoDay(date);
      if (d == null) {
        out[ImageFormField.aiDate] = ImageFormIssue.aiDateFormat;
      } else if (!aiDayInRange(d)) {
        out[ImageFormField.aiDate] = ImageFormIssue.aiDateRange;
      }
    }
  }
  if (v.storyTr.trim().length > storyMax ||
      v.storyEn.trim().length > storyMax) {
    out[ImageFormField.story] = ImageFormIssue.tooLong;
  } else if (v.storyEn.trim().isNotEmpty && v.storyTr.trim().isEmpty) {
    out[ImageFormField.story] = ImageFormIssue.storyNeedsTr;
  }
  final storyUrl = v.storySourceUrl.trim();
  if (storyUrl.isNotEmpty) {
    final uri = Uri.tryParse(storyUrl);
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty ||
        storyUrl.contains(RegExp(r'\s'))) {
      out[ImageFormField.storyUrl] = ImageFormIssue.urlFormat;
    } else if (storyUrl.length > 2000) {
      out[ImageFormField.storyUrl] = ImageFormIssue.tooLong;
    }
  }
  final hintIssue = hintsIssue(v.hints);
  if (hintIssue != null) out[ImageFormField.hints] = hintIssue;
  if (v.tags.length > tagsMax) {
    out[ImageFormField.tags] = ImageFormIssue.tagsTooMany;
  }
  if (v.locationLabelTr.trim().length > 200 ||
      v.locationLabelEn.trim().length > 200) {
    out[ImageFormField.locationLabels] = ImageFormIssue.tooLong;
  }
  if (v.resultTitleTr.trim().length > 200 ||
      v.resultTitleEn.trim().length > 200) {
    out[ImageFormField.resultTitles] = ImageFormIssue.tooLong;
  }
  return out;
}

/// Longest accepted radius (the database allows up to 5000 km).
const double maxRadiusKm = 5000;

const int _bad = -1 << 40;

/// Parsed year, null for empty, [_bad] for something that is not an integer.
int? _year(String raw) {
  final t = raw.trim();
  if (t.isEmpty) return null;
  // The minus sign may be typed as U+2212.
  return int.tryParse(t.replaceAll('−', '-')) ?? _bad;
}

/// A whole year (U+2212 accepted as the minus sign); null when [raw] is empty
/// or not a whole number.
int? parseYear(String raw) {
  final y = _year(raw);
  return y == null || y == _bad ? null : y;
}

final RegExp _decimal = RegExp(r'^-?(\d+\.?\d*|\.\d+)$');

/// A decimal number typed by a person: "41.0136" or "41,0136", U+2212 as the
/// minus sign. Null for empty, text, NaN and infinity.
double? parseDecimal(String raw) {
  final t = raw.trim().replaceAll('−', '-').replaceAll(',', '.');
  if (!_decimal.hasMatch(t)) return null;
  final d = double.tryParse(t);
  return d == null || !d.isFinite ? null : d;
}

/// A number as text without a useless ".0" ("5" for 5.0, "3.5" for 3.5).
String formatNumber(double v) {
  final s = v.toString();
  return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
}

/// True when the five draft fields pass the help checks (the only ones the
/// A8.3c save sends).
bool draftValid(ImageFormValues v) {
  final issues = checkImageForm(v);
  return !issues.containsKey(ImageFormField.title) &&
      !issues.containsKey(ImageFormField.era) &&
      !issues.containsKey(ImageFormField.region) &&
      !issues.containsKey(ImageFormField.country);
}

/// The input a server error code points at; null = page-level notice.
ImageFormField? fieldForErrorCode(String code) => switch (code) {
  'invalid_internal_title' => ImageFormField.title,
  'invalid_kind' || 'kind_mismatch' => ImageFormField.kind,
  'invalid_era' => ImageFormField.era,
  'invalid_region' => ImageFormField.region,
  'invalid_country' || 'region_country_mismatch' => ImageFormField.country,
  'invalid_year' => ImageFormField.years,
  'invalid_url' => ImageFormField.sourceUrl,
  'invalid_ai_model' => ImageFormField.aiModel,
  'invalid_ai_prompt' => ImageFormField.aiPrompt,
  'invalid_ai_date' => ImageFormField.aiDate,
  'invalid_ai_checks' => ImageFormField.aiChecks,
  'invalid_hints' => ImageFormField.hints,
  'invalid_story' => ImageFormField.story,
  'invalid_tags' => ImageFormField.tags,
  'invalid_source_name' => ImageFormField.sourceName,
  'invalid_author' => ImageFormField.author,
  'invalid_license' => ImageFormField.license,
  'invalid_latitude' => ImageFormField.latitude,
  'invalid_longitude' => ImageFormField.longitude,
  'invalid_radius' => ImageFormField.radius,
  'invalid_location_label' => ImageFormField.locationLabels,
  'invalid_result_title' => ImageFormField.resultTitles,
  _ => null,
};

/// The first problem of the hint cards, or null. Cards are positioned by their
/// order on the server, so a gap would silently move a later card up: it is
/// reported instead.
ImageFormIssue? hintsIssue(List<HintDraft> hints) {
  var sawEmpty = false;
  ImageFormIssue? issue;
  for (final h in hints) {
    if (h.isEmpty) {
      sawEmpty = true;
      continue;
    }
    if (!h.isFilled) return ImageFormIssue.hintIncomplete;
    if (h.tooLong) return ImageFormIssue.tooLong;
    if (sawEmpty) issue = ImageFormIssue.hintGap;
  }
  return issue;
}

/// A tag the way the server wants it (`[a-z0-9_]{2,32}`) made from what was
/// typed: lower case, Turkish letters turned into plain ones, every other
/// run of characters one underscore, no leading or trailing underscore. Help
/// only; null when nothing usable is left. The server decides.
String? slugifyTag(String raw) {
  const map = {
    'ç': 'c',
    'ğ': 'g',
    'ı': 'i',
    'ö': 'o',
    'ş': 's',
    'ü': 'u',
    'â': 'a',
    'î': 'i',
    'û': 'u',
  };
  final lower = raw.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();
  final buf = StringBuffer();
  for (final rune in lower.runes) {
    final ch = String.fromCharCode(rune);
    buf.write(map[ch] ?? ch);
  }
  final slug = buf
      .toString()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  return slug.isEmpty ? null : slug;
}

/// Why a typed tag cannot be added: null when it can.
enum TagProblem { empty, length, duplicate, full }

TagProblem? tagProblem(String? slug, List<String> existing) {
  if (slug == null) return TagProblem.empty;
  if (slug.length < 2 || slug.length > 32) return TagProblem.length;
  if (existing.contains(slug)) return TagProblem.duplicate;
  if (existing.length >= tagsMax) return TagProblem.full;
  return null;
}

/// `YYYY-MM-DD` that is a real calendar day, else null.
DateTime? parseIsoDay(String raw) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(raw.trim());
  if (m == null) return null;
  final y = int.parse(m.group(1)!);
  final mo = int.parse(m.group(2)!);
  final d = int.parse(m.group(3)!);
  final day = DateTime.utc(y, mo, d);
  return day.year == y && day.month == mo && day.day == d ? day : null;
}

/// The server accepts 2000-01-01 up to tomorrow (Istanbul). Help check that
/// is a day more lenient than the server at the far end ([now] for tests).
bool aiDayInRange(DateTime day, {DateTime? now}) {
  final latest = (now ?? DateTime.now()).toUtc().add(const Duration(days: 2));
  return !day.isBefore(DateTime.utc(2000)) && !day.isAfter(latest);
}

/// Sample licences the select offers (all on the server whitelist); anything
/// else is typed under "Other" and the server checks it.
const List<String> imageFormLicenses = [
  'Public Domain',
  'CC0 1.0',
  'CC BY 4.0',
  'CC BY 3.0',
  'CC BY-SA 4.0',
  'CC BY-SA 3.0',
];

/// Long-side thresholds shown in the file checks (A8.3a K5).
const int publishMinLongSide = 1600;
const int draftMinLongSide = 1000;

// --- A8.3c-3: game frame ratio and publish rules --------------------------

/// The game shows every photo cropped (`BoxFit.cover`) in a 3:2 frame.
const double gameFrameRatio = 3 / 2;

/// A warning shows when less of the image than this stays visible.
const double ratioWarnBelow = 0.80;

/// The share (0..1) of the image the game's 3:2 frame shows: the long side
/// of the mismatch is cropped. 3:2 = 1, 4:3 = 0.89, 1:1 = 0.67, 16:9 = 0.84.
double visibleShareInGameFrame(int width, int height) {
  if (width <= 0 || height <= 0) return 1;
  final r = width / height;
  return r < gameFrameRatio ? r / gameFrameRatio : gameFrameRatio / r;
}

/// Warn (never block) when too much of the image is cropped in the game.
bool ratioWarning(int width, int height) =>
    // The small margin keeps the exact edges (1.2 and 1.875) warning-free.
    visibleShareInGameFrame(width, height) < ratioWarnBelow - 1e-9;

/// The publish rules the "Publish check" card lists, in a fixed order; the
/// licence rule is for real photos, the historical checks for AI images.
/// The server's list decides which of them fail.
List<String> publishRuleCodes(String kind) => [
  AdminPublishProblem.archived,
  AdminPublishProblem.answerMissing,
  AdminPublishProblem.hintsMissing,
  AdminPublishProblem.storyMissing,
  AdminPublishProblem.resolutionTooLow,
  if (kind == 'ai')
    AdminPublishProblem.aiChecksMissing
  else
    AdminPublishProblem.licenseNotAllowed,
];
