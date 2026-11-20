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

  /// `draft` | `review` | `published`; anything else is shown as it is.
  String adminImageStatus(String status) => switch (status) {
    'draft' => adminStatusDraft,
    'review' => adminStatusReview,
    'published' => adminStatusPublished,
    _ => status,
  };
}
