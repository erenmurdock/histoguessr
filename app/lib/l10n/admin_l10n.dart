import '../core/auth/mfa_service.dart';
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
    'constraint_violation' => adminImageErrorConstraintViolation,
    _ => adminImageErrorGeneric,
  };

  /// `draft` | `review` | `published`; anything else is shown as it is.
  String adminImageStatus(String status) => switch (status) {
    'draft' => adminStatusDraft,
    'review' => adminStatusReview,
    'published' => adminStatusPublished,
    _ => status,
  };
}
