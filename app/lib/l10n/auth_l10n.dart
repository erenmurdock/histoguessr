import '../core/auth/auth_error.dart';
import 'app_localizations.dart';

extension AuthErrorL10n on AppLocalizations {
  /// User-facing text for a login error (exhaustive; never a raw message).
  String messageForAuth(AuthError error) => switch (error.kind) {
    AuthErrorKind.rateLimited => authErrorRateLimited,
    AuthErrorKind.invalidEmail => authErrorInvalidEmail,
    AuthErrorKind.identityConflict => authErrorIdentityConflict,
    AuthErrorKind.expiredLink => authErrorExpiredLink,
    AuthErrorKind.wrongBrowser => authErrorWrongBrowser,
    AuthErrorKind.invalidCode => authErrorInvalidCode,
    AuthErrorKind.cancelled => authErrorCancelled,
    AuthErrorKind.providerUnavailable => authErrorProviderUnavailable,
    AuthErrorKind.network => authErrorNetwork,
    AuthErrorKind.captcha => captchaFailedMessage,
    AuthErrorKind.unknown => authErrorUnknown,
  };
}
