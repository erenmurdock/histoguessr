import '../../../core/api/models/admin_models.dart';
import 'image_form_answer.dart';
import 'image_form_state.dart';

/// What creating a NEW image from [ImageFormValues] sends (A8.4): the one
/// chain shared by the form's "Save as draft" and the bulk import, so both
/// follow the same rules. Pure Dart.
class CreatePlan {
  const CreatePlan({
    required this.issues,
    required this.draftOk,
    required this.answer,
    required this.fields,
  });

  /// Every help check that failed (see [checkImageForm]).
  final Map<ImageFormField, ImageFormIssue> issues;

  /// The five draft fields pass; without it nothing can be created.
  final bool draftOk;

  /// The answer part: sent only when complete and valid ([planAnswer]).
  final AnswerPlan answer;

  /// The `fields` object for `admin_create_image` (draft fields + the answer
  /// keys when they go along). Only meaningful when [draftOk].
  final AdminImageFields fields;

  /// The answer part is complete and valid, so it goes along with the draft.
  bool get answerComplete => answer.missing.isEmpty && answer.invalid.isEmpty;
}

/// The create plan of [v]: help checks, the answer rule of A8.3c-2a/2b, and
/// the payload. A row whose answer is incomplete is still a valid draft.
CreatePlan planCreate(ImageFormValues v) {
  final issues = checkImageForm(v);
  final answer = planAnswer(v, const ImageFormValues(), hasServerAnswer: false);
  return CreatePlan(
    issues: issues,
    draftOk: draftValid(v),
    answer: answer,
    fields: AdminImageFields({...v.draftFields().values, ...answer.fields}),
  );
}
