// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get yearSliderTitle => 'When?';

  @override
  String get yearSliderMaxPoints => '5,000 points';

  @override
  String get yearSliderHint => 'Year slider (recent eras are wider)';

  @override
  String get yearSliderSemanticLabel => 'Guessed year';

  @override
  String get yearSliderBack10 => 'Back 10 years';

  @override
  String get yearSliderBack1 => 'Back 1 year';

  @override
  String get yearSliderForward1 => 'Forward 1 year';

  @override
  String get yearSliderForward10 => 'Forward 10 years';

  @override
  String get eraBc => 'BC';

  @override
  String get eraAd => 'AD';

  @override
  String get whereTitle => 'Where?';

  @override
  String get whereMaxPoints => '5,000 points';

  @override
  String get whereHint =>
      'Click the map to drop your pin. Zoom in to fine-tune it.';

  @override
  String get whereMapSemanticLabel => 'Guess map';

  @override
  String get whereMapSemanticHint => 'Drop the pin at the map centre';

  @override
  String get whereZoomIn => 'Zoom in';

  @override
  String get whereZoomOut => 'Zoom out';

  @override
  String get whereNoPin => 'No pin dropped yet';

  @override
  String whereNearPlace(String name) {
    return 'Near $name';
  }

  @override
  String whereNearestPlace(String name) {
    return 'Nearest: $name';
  }

  @override
  String get coordNorth => 'N';

  @override
  String get coordSouth => 'S';

  @override
  String get coordEast => 'E';

  @override
  String get coordWest => 'W';

  @override
  String get errorNotAuthenticated =>
      'Could not sign in. Reload the page and try again.';

  @override
  String get errorGameNotFound => 'Game not found.';

  @override
  String get errorRoundNotFound => 'Round not found.';

  @override
  String get errorInvalidEra => 'The selected era is not valid.';

  @override
  String get errorInvalidRegion => 'The selected region is not valid.';

  @override
  String get errorInvalidKind => 'The selected image type is not valid.';

  @override
  String get errorInvalidTimeLimit => 'The selected time limit is not valid.';

  @override
  String get errorInvalidYear => 'The year is not valid.';

  @override
  String get errorInvalidLatitude => 'The location is not valid (latitude).';

  @override
  String get errorInvalidLongitude => 'The location is not valid (longitude).';

  @override
  String get errorGuessIncomplete =>
      'A guess needs both a year and a location.';

  @override
  String get errorGameFinished => 'This game is finished.';

  @override
  String get errorRoundAlreadyGuessed => 'You already guessed this round.';

  @override
  String get errorRoundClosed => 'This round is closed.';

  @override
  String get errorNoMoreHints => 'There are no more hints.';

  @override
  String get errorHintsDisabled =>
      'Hints are not available in the Daily Challenge.';

  @override
  String get errorNotEnoughImages =>
      'Not enough images match these filters. Widen them.';

  @override
  String get errorRoundUnavailable => 'This round is not available right now.';

  @override
  String get errorModeNotSupported => 'This game mode is not supported.';

  @override
  String get errorNetworkError =>
      'Could not connect. Check your internet connection and try again.';

  @override
  String get errorParseError => 'The server sent an unexpected response.';

  @override
  String get errorUnknownGameError => 'An unexpected error occurred.';
}
