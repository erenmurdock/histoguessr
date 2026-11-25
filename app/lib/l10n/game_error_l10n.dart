import '../core/api/game_error.dart';
import 'admin_l10n.dart';
import 'app_localizations.dart';

extension GameErrorL10n on AppLocalizations {
  /// User-facing text for a [GameError] (exhaustive over the sealed class).
  String messageFor(GameError error) => switch (error) {
    NotAuthenticated() => errorNotAuthenticated,
    GameNotFound() => errorGameNotFound,
    RoundNotFound() => errorRoundNotFound,
    InvalidEra() => errorInvalidEra,
    InvalidRegion() => errorInvalidRegion,
    InvalidKind() => errorInvalidKind,
    InvalidTimeLimit() => errorInvalidTimeLimit,
    InvalidYear() => errorInvalidYear,
    InvalidLatitude() => errorInvalidLatitude,
    InvalidLongitude() => errorInvalidLongitude,
    GuessIncomplete() => errorGuessIncomplete,
    GameFinished() => errorGameFinished,
    GameNotFinished() => errorGameNotFinished,
    NotAnonymous() => errorNotAnonymous,
    NotPermanent() => errorNotPermanent,
    TooManyTickets() => errorTooManyTickets,
    TicketInvalid() => errorTicketInvalid,
    ConfirmMismatch() => errorConfirmMismatch,
    ReauthRequired() => errorReauthRequired,
    AdminAccount() => errorAdminAccount,
    AdminRequired() => errorAdminRequired,
    MfaRequired() => errorMfaRequired,
    InvalidLimit() => errorInvalidLimit,
    InvalidOffset() => errorInvalidOffset,
    InvalidFilter() => errorInvalidFilter,
    InvalidQuery() => errorInvalidQuery,
    AdminImageError(:final code) => adminImageErrorMessage(code),
    InvalidDisplayName() => errorInvalidDisplayName,
    RoundAlreadyGuessed() => errorRoundAlreadyGuessed,
    RoundClosed() => errorRoundClosed,
    NoMoreHints() => errorNoMoreHints,
    HintsDisabled() => errorHintsDisabled,
    NotEnoughImages() => errorNotEnoughImages,
    RoundUnavailable() => errorRoundUnavailable,
    ModeNotSupported() => errorModeNotSupported,
    NetworkError() => errorNetworkError,
    ParseError() => errorParseError,
    UnknownGameError() => errorUnknownGameError,
  };
}
