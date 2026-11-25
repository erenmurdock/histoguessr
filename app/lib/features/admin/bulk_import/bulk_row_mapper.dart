import '../../../core/csv/csv_parser.dart';
import '../image_form/image_form_payload.dart';
import '../image_form/image_form_state.dart';
import 'bulk_columns.dart';
import 'bulk_models.dart';

/// Compares names the way an admin types them: lower case, Turkish letters
/// as plain ones, every other run of characters one space ("Orta Çağ" and
/// "orta cag", "early_modern" and "Early Modern" match).
String foldForMatch(String raw) {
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
  final lower = raw.replaceAll('İ', 'i').replaceAll('I', 'i').toLowerCase();
  final buf = StringBuffer();
  for (final rune in lower.runes) {
    final ch = String.fromCharCode(rune);
    buf.write(map[ch] ?? ch);
  }
  return buf.toString().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
}

/// Era and region values the CSV may hold: the database id or the shown name
/// (Turkish or English), compared with [foldForMatch].
class BulkLookup {
  const BulkLookup({required this.eras, required this.regions});

  /// Builds the tables from the active ids and the name functions of each
  /// language.
  factory BulkLookup.build({
    required List<String> eraIds,
    required List<String> regionIds,
    required List<String Function(String id)> eraNames,
    required List<String Function(String id)> regionNames,
  }) {
    Map<String, String> table(
      List<String> ids,
      List<String Function(String id)> names,
    ) {
      final out = <String, String>{};
      for (final id in ids) {
        out[foldForMatch(id)] = id;
        for (final name in names) {
          out.putIfAbsent(foldForMatch(name(id)), () => id);
        }
      }
      return out;
    }

    return BulkLookup(
      eras: table(eraIds, eraNames),
      regions: table(regionIds, regionNames),
    );
  }

  final Map<String, String> eras;
  final Map<String, String> regions;

  String? era(String raw) => eras[foldForMatch(raw)];
  String? region(String raw) => regions[foldForMatch(raw)];
}

/// The CSV file read: file-level problems, unknown columns and the rows.
class BulkCsv {
  const BulkCsv({
    this.problems = const [],
    this.unknownColumns = const [],
    this.drafts = const [],
  });

  final List<BulkFileProblem> problems;
  final List<String> unknownColumns;
  final List<BulkDraft> drafts;

  bool get ok => problems.isEmpty;
}

/// Reads the CSV text: header checks, then every data row through the form's
/// own rules ([planCreate]).
BulkCsv readBulkCsv(String text, BulkLookup lookup) {
  final List<List<String>> records;
  try {
    records = parseCsv(text);
  } on CsvFormatException {
    return const BulkCsv(problems: [BulkFileProblem.malformed]);
  }
  if (records.isEmpty) {
    return const BulkCsv(problems: [BulkFileProblem.noHeader]);
  }
  final header = [for (final c in records.first) normalizeColumn(c)];
  final problems = <BulkFileProblem>[];
  if (header.toSet().length != header.length) {
    problems.add(BulkFileProblem.duplicateColumn);
  }
  if (!header.contains('file')) problems.add(BulkFileProblem.fileColumnMissing);
  final unknown = [
    for (final h in header)
      if (h.isNotEmpty && !bulkColumns.contains(h)) h,
  ];
  if (problems.isNotEmpty) {
    return BulkCsv(problems: problems, unknownColumns: unknown);
  }
  final rows = records.skip(1).toList();
  if (rows.isEmpty) {
    return BulkCsv(
      problems: const [BulkFileProblem.noRows],
      unknownColumns: unknown,
    );
  }
  if (rows.length > bulkMaxItems) {
    return BulkCsv(
      problems: const [BulkFileProblem.tooManyRows],
      unknownColumns: unknown,
    );
  }
  final drafts = <BulkDraft>[];
  for (var i = 0; i < rows.length; i++) {
    final cells = <String, String>{};
    for (var c = 0; c < header.length; c++) {
      if (header[c].isEmpty) continue;
      cells[header[c]] = c < rows[i].length ? rows[i][c] : '';
    }
    drafts.add(analyzeBulkRow(i + 1, cells, lookup));
  }
  return BulkCsv(unknownColumns: unknown, drafts: drafts);
}

bool? _bool(String raw) {
  switch (raw.trim().toLowerCase()) {
    case '':
    case 'false':
    case '0':
    case 'no':
    case 'hayir':
    case 'hayır':
    case 'h':
      return false;
    case 'true':
    case '1':
    case 'yes':
    case 'evet':
    case 'e':
      return true;
  }
  return null;
}

/// One CSV row (cells by normalised column name) through the form rules.
BulkDraft analyzeBulkRow(
  int number,
  Map<String, String> cells,
  BulkLookup lookup,
) {
  String cell(String name) => cells[name] ?? '';
  final errors = <BulkIssue>[];
  final warnings = <BulkIssue>[];

  final file = cell('file').trim();
  if (file.isEmpty) {
    errors.add(const BulkIssue('file', kind: BulkIssueKind.fileMissingCell));
  }

  final kindRaw = cell('kind').trim().toLowerCase();
  final kind = kindRaw == 'ai' ? 'ai' : 'real';
  if (kindRaw != 'real' && kindRaw != 'ai') {
    errors.add(const BulkIssue('kind', kind: BulkIssueKind.invalidKind));
  }

  String? eraId;
  final eraRaw = cell('era').trim();
  var eraUnknown = false;
  if (eraRaw.isNotEmpty) {
    eraId = lookup.era(eraRaw);
    if (eraId == null) {
      eraUnknown = true;
      errors.add(const BulkIssue('era', kind: BulkIssueKind.unknownEra));
    }
  }
  String? regionId;
  final regionRaw = cell('region').trim();
  var regionUnknown = false;
  if (regionRaw.isNotEmpty) {
    regionId = lookup.region(regionRaw);
    if (regionId == null) {
      regionUnknown = true;
      errors.add(const BulkIssue('region', kind: BulkIssueKind.unknownRegion));
    }
  }

  bool check(String column) {
    final b = _bool(cell(column));
    if (b == null) {
      errors.add(BulkIssue(column, kind: BulkIssueKind.invalidBoolean));
      return false;
    }
    return b;
  }

  final clothing = check('ai_check_clothing');
  final architecture = check('ai_check_architecture');
  final objectsText = check('ai_check_objects_text');

  final tags = <String>[];
  final tagsRaw = cell('theme_tags');
  var badTag = false;
  for (final part in tagsRaw.split('|')) {
    if (part.trim().isEmpty) continue;
    final slug = slugifyTag(part);
    if (tagProblem(slug, const []) != null) {
      badTag = true;
    } else if (!tags.contains(slug)) {
      tags.add(slug!);
    }
  }
  if (badTag) {
    errors.add(const BulkIssue('theme_tags', kind: BulkIssueKind.invalidTag));
  }

  final values = ImageFormValues(
    kind: kind,
    eraId: eraId,
    regionId: regionId,
    countryCode: cell('country_code').trim().toUpperCase(),
    title: cell('internal_title'),
    yearMin: cell('year_min'),
    yearMax: cell('year_max'),
    sourceUrl: cell('source_url'),
    sourceName: cell('source_name'),
    author: cell('author'),
    license: cell('license'),
    lat: cell('lat'),
    lng: cell('lng'),
    radius: cell('acceptance_radius_km'),
    locationLabelTr: cell('location_label_tr'),
    locationLabelEn: cell('location_label_en'),
    resultTitleTr: cell('result_title_tr'),
    resultTitleEn: cell('result_title_en'),
    aiModel: cell('ai_model'),
    aiPrompt: cell('ai_prompt'),
    aiGeneratedOn: cell('ai_generated_on'),
    aiClothing: clothing,
    aiArchitecture: architecture,
    aiObjectsText: objectsText,
    hints: [
      for (var i = 1; i <= 3; i++)
        HintDraft(
          titleTr: cell('hint${i}_title_tr'),
          titleEn: cell('hint${i}_title_en'),
          bodyTr: cell('hint${i}_body_tr'),
          bodyEn: cell('hint${i}_body_en'),
        ),
    ],
    storyTr: cell('story_tr'),
    storyEn: cell('story_en'),
    storySourceUrl: cell('story_source_url'),
    tags: tags,
  );

  final plan = planCreate(values);
  for (final e in plan.issues.entries) {
    // An unknown era / region is already reported with its own text.
    if (e.key == ImageFormField.era && eraUnknown) continue;
    if (e.key == ImageFormField.region && regionUnknown) continue;
    errors.add(BulkIssue(columnOfField(e.key), form: e.value));
  }
  if (plan.answer.missing.isNotEmpty) {
    warnings.add(
      BulkIssue(
        'answer',
        kind: BulkIssueKind.answerIncomplete,
        detail: plan.answer.missing.map(columnOfPart).join(', '),
      ),
    );
  }

  if (kind == 'real') {
    final ai = [
      if (cell('ai_model').trim().isNotEmpty) 'ai_model',
      if (cell('ai_generated_on').trim().isNotEmpty) 'ai_generated_on',
      if (cell('ai_prompt').trim().isNotEmpty) 'ai_prompt',
      if (clothing || architecture || objectsText) 'ai_check_…',
    ];
    if (ai.isNotEmpty) {
      warnings.add(
        BulkIssue(
          ai.first,
          kind: BulkIssueKind.ignoredAiFields,
          detail: ai.join(', '),
        ),
      );
    }
  } else {
    final src = [
      if (cell('source_url').trim().isNotEmpty) 'source_url',
      if (cell('source_name').trim().isNotEmpty) 'source_name',
      if (cell('author').trim().isNotEmpty) 'author',
      if (cell('license').trim().isNotEmpty) 'license',
    ];
    if (src.isNotEmpty) {
      warnings.add(
        BulkIssue(
          src.first,
          kind: BulkIssueKind.ignoredSourceFields,
          detail: src.join(', '),
        ),
      );
    }
  }

  return BulkDraft(
    number: number,
    fileName: file,
    values: values,
    plan: plan,
    errors: errors,
    warnings: warnings,
  );
}
