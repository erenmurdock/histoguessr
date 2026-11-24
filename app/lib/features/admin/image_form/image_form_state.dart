import '../../../core/api/models/admin_models.dart';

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
}

/// The values of the form as text, the way the inputs hold them (pure Dart).
///
/// The five draft fields are saved by the A8.3c "Save as draft" button. The
/// year, source and licence fields live in the answer row, which the server
/// only writes together with the place (A8.3c-2): they are kept and counted as
/// changes here but NOT sent yet (`draftFields` never includes them).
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
  });

  /// Initial values of an existing image.
  factory ImageFormValues.fromDetail(AdminImageDetail d) {
    final a = d.answer;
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
  );

  /// The five fields `admin_create_image` needs and "Save as draft" sends.
  Map<String, Object?> get _draftMap => {
    'kind': kind,
    'era_id': eraId,
    'region_id': regionId,
    'country_code': countryCode.trim(),
    'internal_title': title.trim(),
  };

  /// What a NEW draft sends: every draft key.
  AdminImageFields draftFields() => AdminImageFields(_draftMap);

  /// What an update sends: only the draft keys that differ from [base].
  /// Null when nothing changed.
  AdminImageFields? draftChanges(ImageFormValues base) {
    final now = _draftMap;
    final before = base._draftMap;
    final changed = {
      for (final e in now.entries)
        if (e.value != before[e.key]) e.key: e.value,
    };
    return changed.isEmpty ? null : AdminImageFields(changed);
  }

  /// True when a draft field (the ones that are saved) differs from [base].
  bool draftDiffers(ImageFormValues base) => draftChanges(base) != null;

  /// True when any field, saved or not, differs from [base].
  bool differs(ImageFormValues base) =>
      draftDiffers(base) ||
      yearMin.trim() != base.yearMin.trim() ||
      yearMax.trim() != base.yearMax.trim() ||
      sourceUrl.trim() != base.sourceUrl.trim() ||
      sourceName.trim() != base.sourceName.trim() ||
      author.trim() != base.author.trim() ||
      license.trim() != base.license.trim();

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
      license == other.license;

  @override
  int get hashCode => Object.hash(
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
  );
}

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
  }
  return out;
}

const int _bad = -1 << 40;

/// Parsed year, null for empty, [_bad] for something that is not an integer.
int? _year(String raw) {
  final t = raw.trim();
  if (t.isEmpty) return null;
  // The minus sign may be typed as U+2212.
  return int.tryParse(t.replaceAll('−', '-')) ?? _bad;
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
  'invalid_source_name' => ImageFormField.sourceName,
  'invalid_author' => ImageFormField.author,
  'invalid_license' => ImageFormField.license,
  _ => null,
};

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
