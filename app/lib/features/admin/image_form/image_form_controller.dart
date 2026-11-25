import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/game_error.dart';
import '../../../core/api/models/admin_models.dart';
import '../../../core/providers.dart';
import '../../../core/upload/image_upload_api.dart';
import '../../../core/upload/upload_error.dart';
import 'image_form_answer.dart';
import 'image_form_state.dart';

enum ImageFormPhase { loading, ready, uploading, saving, failed }

/// Everything the admin image form screen shows (A8.3c). Holds the secret
/// answer fields: never logged or printed.
class ImageFormState {
  const ImageFormState({
    this.phase = ImageFormPhase.loading,
    this.values = const ImageFormValues(),
    this.baseline = const ImageFormValues(),
    this.detail,
    this.upload,
    this.uploadError,
    this.saveError,
    this.loadError,
    this.showIssues = false,
    this.savedId,
    this.carryAnswer = false,
    this.statusChanged = false,
  });

  final ImageFormPhase phase;

  /// What the inputs hold now / what the server last gave (the "clean" form).
  final ImageFormValues values;
  final ImageFormValues baseline;

  /// The stored image; null for a new one.
  final AdminImageDetail? detail;

  /// A file prepared and uploaded in this session, not yet attached.
  final UploadedImage? upload;

  /// [ImageUploadError] code of the last failed file upload.
  final String? uploadError;

  /// The last failed save (error code and which input it points at).
  final GameError? saveError;
  final Object? loadError;

  /// Help messages show from the first save attempt on.
  final bool showIssues;

  /// Set once a NEW image was created: the screen moves to its page.
  final String? savedId;

  /// The new image was saved without its answer part (incomplete): the typed
  /// answer values travel to the new page so they are not lost.
  final bool carryAnswer;

  /// The last successful write was a status change (not a draft save).
  final bool statusChanged;

  bool get isNew => detail == null;

  /// Edit revision to send back; null for a new image.
  int? get revision => detail?.revision;

  /// Anything unsaved.
  bool get dirty => values.differs(baseline) || upload != null;

  bool get busy =>
      phase == ImageFormPhase.uploading || phase == ImageFormPhase.saving;

  bool get hasServerAnswer => detail?.answer != null;

  /// What the answer part of a save would do right now.
  AnswerPlan get answerPlan =>
      planAnswer(values, baseline, hasServerAnswer: hasServerAnswer);

  /// Required answer pieces still empty or invalid.
  List<AnswerPart> get answerMissing => answerPlan.missing;

  /// Optional pieces (story, link, tags, hints) that are filled but invalid.
  List<InvalidPart> get answerInvalid => answerPlan.invalid;

  /// Something of the answer part was typed (a fresh form stays quiet).
  bool get _answerTyped =>
      values.answerView.values.any(
        (v) => v != null && !(v is List && v.isEmpty),
      ) ||
      values.hints.any((h) => !h.isEmpty);

  /// The "answer not saved, missing: …" note shows once a save was tried or
  /// answer values were typed.
  bool get answerNoteVisible =>
      answerMissing.isNotEmpty && (showIssues || _answerTyped);

  /// The separate "answer not saved: piece is invalid" note.
  bool get answerInvalidNoteVisible => answerInvalid.isNotEmpty;

  /// "Save as draft" has something to send: a file, a changed draft field, or
  /// a complete answer part with changes (a new image needs its file). The
  /// fields still have to pass [draftValid] when it is pressed.
  bool get canSave {
    if (phase != ImageFormPhase.ready) return false;
    if (isNew) return upload != null;
    return upload != null || values.draftDiffers(baseline) || answerPlan.send;
  }

  /// File shown in the preview and the checks: the new upload, else the
  /// stored one.
  String? get storageKey => upload?.storageKey ?? detail?.storageKey;
  int? get width => upload?.width ?? detail?.width;
  int? get height => upload?.height ?? detail?.height;

  /// Input the last save error points at.
  ImageFormField? get errorField {
    final e = saveError;
    if (e == null) return null;
    // `invalid_url` is the code of two inputs: the story link when only that
    // one fails the help check, else the source link.
    if (e.code == 'invalid_url') {
      final issues = checkImageForm(values);
      if (issues.containsKey(ImageFormField.storyUrl) &&
          !issues.containsKey(ImageFormField.sourceUrl)) {
        return ImageFormField.storyUrl;
      }
    }
    return fieldForErrorCode(e.code);
  }

  ImageFormState copyWith({
    ImageFormPhase? phase,
    ImageFormValues? values,
    ImageFormValues? baseline,
    Object? detail = _keep,
    Object? upload = _keep,
    Object? uploadError = _keep,
    Object? saveError = _keep,
    Object? loadError = _keep,
    bool? showIssues,
    Object? savedId = _keep,
    bool? carryAnswer,
    bool? statusChanged,
  }) => ImageFormState(
    phase: phase ?? this.phase,
    values: values ?? this.values,
    baseline: baseline ?? this.baseline,
    detail: identical(detail, _keep)
        ? this.detail
        : detail as AdminImageDetail?,
    upload: identical(upload, _keep) ? this.upload : upload as UploadedImage?,
    uploadError: identical(uploadError, _keep)
        ? this.uploadError
        : uploadError as String?,
    saveError: identical(saveError, _keep)
        ? this.saveError
        : saveError as GameError?,
    loadError: identical(loadError, _keep) ? this.loadError : loadError,
    showIssues: showIssues ?? this.showIssues,
    savedId: identical(savedId, _keep) ? this.savedId : savedId as String?,
    carryAnswer: carryAnswer ?? this.carryAnswer,
    statusChanged: statusChanged ?? this.statusChanged,
  );
}

const Object _keep = Object();

/// One controller per image id (`null` = new image).
final imageFormControllerProvider = NotifierProvider.autoDispose
    .family<ImageFormController, ImageFormState, String?>(
      ImageFormController.new,
    );

class ImageFormController extends Notifier<ImageFormState> {
  ImageFormController(this.imageId);

  /// Null for the "new image" page.
  final String? imageId;

  @override
  ImageFormState build() => ImageFormState(
    phase: imageId == null ? ImageFormPhase.ready : ImageFormPhase.loading,
  );

  /// Reads the image (an existing one); [carried] holds the answer values typed
  /// on the "new image" page when that answer was incomplete and could not be
  /// saved: they stay in the form and keep it "dirty".
  Future<void> load({ImageFormValues? carried}) async {
    final id = imageId;
    if (id == null) return;
    state = const ImageFormState(phase: ImageFormPhase.loading);
    try {
      final d = await ref.read(gameApiProvider).adminGetImage(id);
      if (!ref.mounted) return;
      final base = ImageFormValues.fromDetail(d);
      state = ImageFormState(
        phase: ImageFormPhase.ready,
        detail: d,
        baseline: base,
        values: carried == null ? base : base.withAnswerOf(carried),
      );
    } on Object catch (e) {
      if (!ref.mounted) return;
      state = ImageFormState(phase: ImageFormPhase.failed, loadError: e);
    }
  }

  void setValues(ImageFormValues values) {
    if (state.busy) return;
    state = state.copyWith(values: values, saveError: null);
  }

  /// Opens the chooser, prepares and uploads the file (the A8.3b pipeline).
  Future<void> pickFile() async {
    if (state.busy) return;
    final picked = await ref.read(imageFilePickerProvider)();
    if (picked == null || !ref.mounted) return;
    state = state.copyWith(phase: ImageFormPhase.uploading, uploadError: null);
    try {
      final uploaded = await ref
          .read(imageUploadServiceProvider)
          .upload(picked.bytes);
      if (!ref.mounted) return;
      state = state.copyWith(phase: ImageFormPhase.ready, upload: uploaded);
    } on ImageUploadError catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(phase: ImageFormPhase.ready, uploadError: e.code);
    } on Object {
      if (!ref.mounted) return;
      state = state.copyWith(
        phase: ImageFormPhase.ready,
        uploadError: 'unknown',
      );
    }
  }

  /// "Save as draft": the draft fields plus, when it is complete, the answer
  /// part (see [planAnswer]). The id of a newly created image comes back in
  /// `savedId`.
  Future<void> saveDraft() async {
    if (state.busy) return;
    if (!state.canSave) return;
    if (!draftValid(state.values)) {
      state = state.copyWith(showIssues: true);
      return;
    }
    final api = ref.read(gameApiProvider);
    final values = state.values;
    final upload = state.upload;
    final plan = state.answerPlan;
    state = state.copyWith(
      phase: ImageFormPhase.saving,
      saveError: null,
      showIssues: true,
    );
    try {
      final AdminImageDetail d;
      if (state.detail == null) {
        d = await api.adminCreateImage(
          uploadId: upload!.uploadId,
          fields: AdminImageFields({
            ...values.draftFields().values,
            ...plan.fields,
          }),
        );
      } else {
        d = await api.adminUpdateImage(
          state.detail!.id,
          revision: state.detail!.revision,
          fields: _merge(values.draftChanges(state.baseline), plan.fields),
          uploadId: upload?.uploadId,
        );
      }
      if (!ref.mounted) return;
      final wasNew = state.detail == null;
      final base = ImageFormValues.fromDetail(d);
      state = state.copyWith(
        phase: ImageFormPhase.ready,
        detail: d,
        baseline: base,
        // An answer that was not sent stays in the form.
        values: plan.send ? base : base.withAnswerOf(values),
        upload: null,
        uploadError: null,
        savedId: wasNew ? d.id : null,
        carryAnswer: wasNew && !plan.send && values.differs(base),
        statusChanged: false,
      );
    } on Object catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        phase: ImageFormPhase.ready,
        saveError: GameError.fromException(e),
      );
    }
  }

  /// Moves the stored image to [status] (`draft` | `review` | `published` |
  /// `archived`; `draft` also restores an archived one). Never with unsaved
  /// changes: the screen asks to save first, nothing is saved silently here.
  Future<void> setStatus(String status) async {
    final d = state.detail;
    if (state.busy || d == null || state.dirty) return;
    state = state.copyWith(phase: ImageFormPhase.saving, saveError: null);
    try {
      final next = await ref
          .read(gameApiProvider)
          .adminSetImageStatus(d.id, revision: d.revision, status: status);
      if (!ref.mounted) return;
      final base = ImageFormValues.fromDetail(next);
      state = state.copyWith(
        phase: ImageFormPhase.ready,
        detail: next,
        baseline: base,
        values: base,
        statusChanged: true,
      );
    } on Object catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        phase: ImageFormPhase.ready,
        saveError: GameError.fromException(e),
      );
    }
  }

  /// Drops the typed values and reads the image again (after a conflict).
  Future<void> reload() => load();
}

/// The draft changes and the answer keys as one `fields` object; null when
/// both are empty.
AdminImageFields? _merge(AdminImageFields? draft, Map<String, Object?> answer) {
  final all = {...?draft?.values, ...answer};
  return all.isEmpty ? null : AdminImageFields(all);
}
