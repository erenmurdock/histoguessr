import '../../../core/upload/file_pick.dart';
import '../../../core/upload/image_dimensions.dart';
import '../image_form/image_form_answer.dart';
import '../image_form/image_form_payload.dart';
import '../image_form/image_form_state.dart';

/// Problems with the CSV file as a whole.
enum BulkFileProblem {
  notUtf8,
  malformed,
  noHeader,
  fileColumnMissing,
  duplicateColumn,
  tooManyRows,
  tooManyFiles,
  noRows,
}

/// Non-form findings of a row (the form's own findings are
/// [ImageFormIssue]s). Each belongs to one CSV column.
enum BulkIssueKind {
  fileMissingCell,
  fileNotFound,
  fileAmbiguous,
  fileDuplicateInCsv,
  unknownEra,
  unknownRegion,
  invalidKind,
  invalidBoolean,
  invalidTag,
  tooSmall,
  sourceTooLarge,
  belowPublishSize,
  ratio,
  sizeUnknown,
  answerIncomplete,
  ignoredAiFields,
  ignoredSourceFields,
  poolDuplicateTitle,
  poolDuplicateUrl,
  csvDuplicateTitle,
  csvDuplicateUrl,
}

/// One finding of a row: the CSV [column], and either a form issue or a
/// [kind]. [detail] holds a short extra (the missing answer columns).
class BulkIssue {
  const BulkIssue(this.column, {this.kind, this.form, this.detail = ''})
    : assert(kind != null || form != null);

  final String column;
  final BulkIssueKind? kind;
  final ImageFormIssue? form;
  final String detail;
}

/// What running a row did.
enum BulkRun { pending, running, done, failed, skipped }

/// Where a failed row failed.
enum BulkFailureStage { upload, create, other }

class BulkFailure {
  const BulkFailure(this.stage, this.code, {this.error});

  final BulkFailureStage stage;

  /// A constant (upload or create error code), never a message with values.
  final String code;

  /// The original error when it is not an upload/create error (network, ...).
  final Object? error;
}

enum BulkRowStatus { ready, warning, error }

/// A CSV row read and analysed: the values and what the form rules say.
/// Holds secret answer values; never logged.
class BulkDraft {
  const BulkDraft({
    required this.number,
    required this.fileName,
    required this.values,
    required this.plan,
    required this.errors,
    required this.warnings,
  });

  /// 1-based data row (the header is not counted).
  final int number;
  final String fileName;
  final ImageFormValues values;
  final CreatePlan plan;
  final List<BulkIssue> errors;
  final List<BulkIssue> warnings;
}

/// A row of the preview table: the draft plus file, pool and run findings.
class BulkRow {
  const BulkRow({
    required this.draft,
    this.errors = const [],
    this.warnings = const [],
    this.file,
    this.size,
    this.selected = false,
    this.run = BulkRun.pending,
    this.imageId,
    this.failure,
    this.orphan = false,
  });

  final BulkDraft draft;

  /// All errors / warnings (draft + file + pool).
  final List<BulkIssue> errors;
  final List<BulkIssue> warnings;
  final PickedFileHandle? file;
  final ImageSize? size;
  final bool selected;
  final BulkRun run;
  final String? imageId;
  final BulkFailure? failure;

  /// The file was uploaded but `admin_create_image` failed.
  final bool orphan;

  int get number => draft.number;
  String get fileName => draft.fileName;

  BulkRowStatus get status => errors.isNotEmpty
      ? BulkRowStatus.error
      : warnings.isNotEmpty
      ? BulkRowStatus.warning
      : BulkRowStatus.ready;

  /// Can be added: no error, not added yet.
  bool get selectable => errors.isEmpty && run != BulkRun.done;

  BulkRow copyWith({
    List<BulkIssue>? errors,
    List<BulkIssue>? warnings,
    PickedFileHandle? file,
    bool clearFile = false,
    ImageSize? size,
    bool clearSize = false,
    bool? selected,
    BulkRun? run,
    String? imageId,
    BulkFailure? failure,
    bool clearFailure = false,
    bool? orphan,
  }) => BulkRow(
    draft: draft,
    errors: errors ?? this.errors,
    warnings: warnings ?? this.warnings,
    file: clearFile ? null : (file ?? this.file),
    size: clearSize ? null : (size ?? this.size),
    selected: selected ?? this.selected,
    run: run ?? this.run,
    imageId: imageId ?? this.imageId,
    failure: clearFailure ? null : (failure ?? this.failure),
    orphan: orphan ?? this.orphan,
  );
}

/// CSV column names of the answer pieces (for "missing: ..." texts).
String columnOfPart(AnswerPart p) => switch (p) {
  AnswerPart.yearMin => 'year_min',
  AnswerPart.yearMax => 'year_max',
  AnswerPart.latitude => 'lat',
  AnswerPart.longitude => 'lng',
  AnswerPart.radius => 'acceptance_radius_km',
  AnswerPart.locationLabelTr => 'location_label_tr',
  AnswerPart.locationLabelEn => 'location_label_en',
  AnswerPart.resultTitleTr => 'result_title_tr',
  AnswerPart.resultTitleEn => 'result_title_en',
  AnswerPart.sourceUrl => 'source_url',
  AnswerPart.author => 'author',
  AnswerPart.license => 'license',
  AnswerPart.aiModel => 'ai_model',
  AnswerPart.aiPrompt => 'ai_prompt',
  AnswerPart.aiDate => 'ai_generated_on',
};

String columnOfInvalid(InvalidPart p) => switch (p) {
  InvalidPart.story => 'story_tr / story_en',
  InvalidPart.storyUrl => 'story_source_url',
  InvalidPart.tags => 'theme_tags',
  InvalidPart.hints => 'hint1_… / hint3_…',
};

/// CSV column(s) a form field is read from.
String columnOfField(ImageFormField f) => switch (f) {
  ImageFormField.title => 'internal_title',
  ImageFormField.kind => 'kind',
  ImageFormField.era => 'era',
  ImageFormField.region => 'region',
  ImageFormField.country => 'country_code',
  ImageFormField.years => 'year_min / year_max',
  ImageFormField.sourceUrl => 'source_url',
  ImageFormField.sourceName => 'source_name',
  ImageFormField.author => 'author',
  ImageFormField.license => 'license',
  ImageFormField.latitude => 'lat',
  ImageFormField.longitude => 'lng',
  ImageFormField.radius => 'acceptance_radius_km',
  ImageFormField.locationLabels => 'location_label_tr / location_label_en',
  ImageFormField.resultTitles => 'result_title_tr / result_title_en',
  ImageFormField.aiModel => 'ai_model',
  ImageFormField.aiPrompt => 'ai_prompt',
  ImageFormField.aiDate => 'ai_generated_on',
  ImageFormField.aiChecks => 'ai_check_…',
  ImageFormField.hints => 'hint1_… / hint3_…',
  ImageFormField.story => 'story_tr / story_en',
  ImageFormField.storyUrl => 'story_source_url',
  ImageFormField.tags => 'theme_tags',
};
