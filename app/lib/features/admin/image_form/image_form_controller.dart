import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/game_error.dart';
import '../../../core/api/models/admin_models.dart';
import '../../../core/providers.dart';
import '../../../core/upload/image_upload_api.dart';
import '../../../core/upload/upload_error.dart';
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

  bool get isNew => detail == null;

  /// Edit revision to send back; null for a new image.
  int? get revision => detail?.revision;

  /// Anything unsaved (also the fields the A8.3c save does not send yet).
  bool get dirty => values.differs(baseline) || upload != null;

  bool get busy =>
      phase == ImageFormPhase.uploading || phase == ImageFormPhase.saving;

  /// "Save as draft" has something to send (a file for a new image; a new
  /// file or a changed draft field for an existing one). The fields still
  /// have to pass [draftValid] when it is pressed.
  bool get hasDraftChanges {
    if (phase != ImageFormPhase.ready) return false;
    if (isNew) return upload != null;
    return upload != null || values.draftDiffers(baseline);
  }

  /// File shown in the preview and the checks: the new upload, else the
  /// stored one.
  String? get storageKey => upload?.storageKey ?? detail?.storageKey;
  int? get width => upload?.width ?? detail?.width;
  int? get height => upload?.height ?? detail?.height;

  /// Input the last save error points at.
  ImageFormField? get errorField {
    final e = saveError;
    return e == null ? null : fieldForErrorCode(e.code);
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

  /// Reads the image (an existing one); [heldBack] carries the year / source
  /// values typed on the "new image" page, which the server could not take
  /// yet (A8.3c): they stay in the form and keep it "dirty".
  Future<void> load({ImageFormValues? heldBack}) async {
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
        values: heldBack == null ? base : _withHeldBack(base, heldBack),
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

  /// "Save as draft": sends ONLY the draft fields (A8.3c). Returns the
  /// server's answer's id of a newly created image through `savedId`.
  Future<void> saveDraft() async {
    if (state.busy) return;
    if (!state.hasDraftChanges) return;
    if (!draftValid(state.values)) {
      state = state.copyWith(showIssues: true);
      return;
    }
    final api = ref.read(gameApiProvider);
    final values = state.values;
    final upload = state.upload;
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
          fields: values.draftFields(),
        );
      } else {
        d = await api.adminUpdateImage(
          state.detail!.id,
          revision: state.detail!.revision,
          fields: values.draftChanges(state.baseline),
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
        values: _withHeldBack(base, values),
        upload: null,
        uploadError: null,
        savedId: wasNew ? d.id : null,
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

/// [base] with the not-yet-saved answer fields of [typed].
ImageFormValues _withHeldBack(ImageFormValues base, ImageFormValues typed) =>
    base.copyWith(
      yearMin: typed.yearMin,
      yearMax: typed.yearMax,
      sourceUrl: typed.sourceUrl,
      sourceName: typed.sourceName,
      author: typed.author,
      license: typed.license,
    );
