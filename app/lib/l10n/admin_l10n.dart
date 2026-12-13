import '../core/api/models/admin_models.dart';
import '../core/auth/mfa_service.dart';
import '../features/admin/image_form/image_form_answer.dart';
import '../features/admin/image_form/image_form_state.dart';
import 'app_localizations.dart';

extension AdminL10n on AppLocalizations {
  /// User-facing text for an MFA error (exhaustive; never a raw message).
  String messageForMfa(MfaError error) => switch (error.kind) {
    MfaErrorKind.invalidCode => adminMfaErrorInvalid,
    MfaErrorKind.rateLimited => adminMfaErrorRate,
    MfaErrorKind.expired => adminMfaErrorExpired,
    MfaErrorKind.network => adminMfaErrorNetwork,
    MfaErrorKind.unknown => adminMfaErrorUnknown,
  };

  /// Status filter chip / badge text for a status value (same as
  /// [adminImageStatus]); null = "all statuses".
  String adminStatusFilterLabel(String? status) =>
      status == null ? adminFilterAllStatuses : adminImageStatus(status);

  /// Kind filter chip text; null = "all kinds".
  String adminKindFilterLabel(String? kind) => switch (kind) {
    null => adminFilterAllKinds,
    'real' => adminKindReal,
    'ai' => adminKindAi,
    _ => kind,
  };

  /// User-facing text for an A8.3 admin image error code
  /// ([GameError.adminImageCodes] + `constraint_violation`); an unknown code
  /// gets the generic text (never the raw code).
  String adminImageErrorMessage(String code) => switch (code) {
    'invalid_field' => adminImageErrorInvalidField,
    'required_field_missing' => adminImageErrorRequiredFieldMissing,
    'invalid_country' => adminImageErrorInvalidCountry,
    'invalid_internal_title' => adminImageErrorInvalidInternalTitle,
    'invalid_radius' => adminImageErrorInvalidRadius,
    'invalid_location_label' => adminImageErrorInvalidLocationLabel,
    'invalid_result_title' => adminImageErrorInvalidResultTitle,
    'invalid_url' => adminImageErrorInvalidUrl,
    'invalid_author' => adminImageErrorInvalidAuthor,
    'invalid_license' => adminImageErrorInvalidLicense,
    'invalid_source_name' => adminImageErrorInvalidSourceName,
    'invalid_ai_model' => adminImageErrorInvalidAiModel,
    'invalid_ai_prompt' => adminImageErrorInvalidAiPrompt,
    'invalid_ai_date' => adminImageErrorInvalidAiDate,
    'invalid_story' => adminImageErrorInvalidStory,
    'invalid_tags' => adminImageErrorInvalidTags,
    'invalid_hints' => adminImageErrorInvalidHints,
    'invalid_ai_checks' => adminImageErrorInvalidAiChecks,
    'kind_mismatch' => adminImageErrorKindMismatch,
    'region_country_mismatch' => adminImageErrorRegionCountryMismatch,
    'answer_incomplete' => adminImageErrorAnswerIncomplete,
    'invalid_status' => adminImageErrorInvalidStatus,
    'invalid_upload' => adminImageErrorInvalidUpload,
    'image_not_found' => adminImageErrorImageNotFound,
    'upload_invalid' => adminImageErrorUploadInvalid,
    'stale_image' => adminImageErrorStaleImage,
    'image_locked' => adminImageErrorImageLocked,
    'image_in_daily' => adminImageErrorImageInDaily,
    'image_archived' => adminImageErrorImageArchived,
    'not_publishable' => adminImageErrorNotPublishable,
    'too_many_uploads' => adminImageErrorTooManyUploads,
    'duplicate_image' => adminImageErrorDuplicateImage,
    'invalid_ids' => adminImageErrorInvalidIds,
    'image_not_deletable' => adminImageErrorImageNotDeletable,
    'image_in_use' => adminImageErrorImageInUse,
    'constraint_violation' => adminImageErrorConstraintViolation,
    _ => adminImageErrorGeneric,
  };

  /// User-facing text for an A8.3b upload error code ([ImageUploadError]);
  /// an unknown code gets the generic text (never the raw code).
  String adminUploadErrorMessage(String code) => switch (code) {
    'webp_unsupported' => adminUploadErrorWebpUnsupported,
    'decode_failed' => adminUploadErrorDecodeFailed,
    'too_small' => adminUploadErrorTooSmall,
    'input_too_large' => adminUploadErrorInputTooLarge,
    'unsupported' => adminUploadErrorUnsupported,
    'upload_in_progress' => adminUploadErrorInProgress,
    'network_error' => adminUploadErrorNetwork,
    'admin_required' => adminUploadErrorAdminRequired,
    'mfa_required' => adminUploadErrorMfaRequired,
    'too_many_uploads' => adminUploadErrorTooManyUploads,
    'invalid_webp' ||
    'webp_metadata' ||
    'webp_animated' ||
    'invalid_dimensions' ||
    'thumb_mismatch' ||
    'file_too_large' ||
    'payload_too_large' ||
    'invalid_upload' ||
    'client_output_invalid' => adminUploadErrorInvalidFile,
    'duplicate_image' => adminUploadErrorDuplicate,
    'upload_invalid' => adminUploadErrorExpired,
    'storage_failed' || 'key_conflict' => adminUploadErrorStorage,
    'gateway_unauthorized' => adminUploadErrorGateway,
    'function_missing' => adminUploadErrorFunctionMissing,
    _ => adminUploadErrorGeneric,
  };

  /// `draft` | `review` | `published`; anything else is shown as it is.
  String adminImageStatus(String status) => switch (status) {
    'draft' => adminStatusDraft,
    'review' => adminStatusReview,
    'published' => adminStatusPublished,
    'archived' => adminStatusArchived,
    _ => status,
  };

  /// One publish rule as a line of the "Publish check" card (A8.3c-3): the
  /// rule when it is met, the short reason when [problem] is true.
  String adminPublishRuleText(
    String code, {
    required bool problem,
  }) => switch (code) {
    AdminPublishProblem.archived =>
      problem ? adminPublishProblemArchivedBad : adminPublishProblemArchived,
    AdminPublishProblem.answerMissing =>
      problem ? adminPublishProblemAnswerBad : adminPublishProblemAnswer,
    AdminPublishProblem.hintsMissing =>
      problem ? adminPublishProblemHintsBad : adminPublishProblemHints,
    AdminPublishProblem.storyMissing =>
      problem ? adminPublishProblemStoryBad : adminPublishProblemStory,
    AdminPublishProblem.resolutionTooLow =>
      problem
          ? adminPublishProblemResolutionBad
          : adminPublishProblemResolution,
    AdminPublishProblem.licenseNotAllowed =>
      problem ? adminPublishProblemLicenseBad : adminPublishProblemLicense,
    AdminPublishProblem.aiChecksMissing =>
      problem ? adminPublishProblemAiChecksBad : adminPublishProblemAiChecks,
    _ => code,
  };

  /// Help text of a form check (A8.3c).
  String adminFormIssueText(ImageFormIssue issue) => switch (issue) {
    ImageFormIssue.titleRequired => adminFormIssueTitleRequired,
    ImageFormIssue.titleTooLong => adminFormIssueTitleTooLong,
    ImageFormIssue.eraRequired => adminFormIssueEraRequired,
    ImageFormIssue.regionRequired => adminFormIssueRegionRequired,
    ImageFormIssue.countryFormat => adminFormIssueCountryFormat,
    ImageFormIssue.countryRegion => adminFormIssueCountryRegion,
    ImageFormIssue.yearNotNumber => adminFormIssueYearNotNumber,
    ImageFormIssue.yearRange => adminFormIssueYearRange,
    ImageFormIssue.yearOrder => adminFormIssueYearOrder,
    ImageFormIssue.urlFormat => adminFormIssueUrlFormat,
    ImageFormIssue.tooLong => adminFormIssueTooLong,
    ImageFormIssue.coordinateNotNumber => adminFormIssueCoordinateNotNumber,
    ImageFormIssue.latitudeRange => adminFormIssueLatitudeRange,
    ImageFormIssue.longitudeRange => adminFormIssueLongitudeRange,
    ImageFormIssue.radiusNotNumber => adminFormIssueRadiusNotNumber,
    ImageFormIssue.radiusRange => adminFormIssueRadiusRange,
    ImageFormIssue.answerRequired => adminFormIssueAnswerRequired,
    ImageFormIssue.aiDateFormat => adminFormIssueAiDateFormat,
    ImageFormIssue.aiDateRange => adminFormIssueAiDateRange,
    ImageFormIssue.storyNeedsTr => adminFormIssueStoryNeedsTr,
    ImageFormIssue.hintIncomplete => adminFormIssueHintIncomplete,
    ImageFormIssue.hintGap => adminFormIssueHintGap,
    ImageFormIssue.tagsTooMany => adminFormIssueTagsTooMany,
    ImageFormIssue.licenseNotAllowed => adminFormIssueLicenseNotAllowed,
  };

  /// Why a typed tag was not added.
  String adminTagProblemText(TagProblem p) => switch (p) {
    TagProblem.empty => adminFormTagIssueEmpty,
    TagProblem.length => adminFormTagIssueLength,
    TagProblem.duplicate => adminFormTagIssueDuplicate,
    TagProblem.full => adminFormTagIssueFull,
  };

  /// Name of an invalid optional piece in the "answer not saved" note.
  String adminInvalidPartName(InvalidPart part) => switch (part) {
    InvalidPart.story => adminFormSectionStory,
    InvalidPart.storyUrl => adminFormFieldStoryUrl,
    InvalidPart.tags => adminFormSectionTags,
    InvalidPart.hints => adminFormSectionHints,
  };

  /// Name of an answer piece in the "missing" note.
  String adminAnswerPartName(AnswerPart part) => switch (part) {
    AnswerPart.yearMin => adminFormFieldYearMin,
    AnswerPart.yearMax => adminFormFieldYearMax,
    AnswerPart.latitude => adminFormFieldLat,
    AnswerPart.longitude => adminFormFieldLng,
    AnswerPart.radius => adminFormFieldRadius,
    AnswerPart.locationLabelTr => adminFormFieldLocationLabelTr,
    AnswerPart.locationLabelEn => adminFormFieldLocationLabelEn,
    AnswerPart.resultTitleTr => adminFormFieldResultTitleTr,
    AnswerPart.resultTitleEn => adminFormFieldResultTitleEn,
    AnswerPart.sourceUrl => adminFormFieldSourceUrl,
    AnswerPart.author => adminFormFieldAuthor,
    AnswerPart.license => adminFormFieldLicense,
    AnswerPart.aiModel => adminFormFieldAiModel,
    AnswerPart.aiPrompt => adminFormFieldAiPrompt,
    AnswerPart.aiDate => adminFormFieldAiDate,
  };
}
