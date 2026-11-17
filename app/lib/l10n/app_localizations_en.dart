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
  String get whereExpand => 'Enlarge map';

  @override
  String get whereLarger => 'Larger';

  @override
  String get whereSmaller => 'Smaller';

  @override
  String get whereClose => 'Close map';

  @override
  String get whereExpandedPlaceholder => 'Map enlarged';

  @override
  String get whereExpandedPanelSemantic => 'Enlarged guess map';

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

  @override
  String get guessSubtitleFree => 'Free play';

  @override
  String guessSubtitleDaily(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat(
      'd MMMM',
      localeName,
    );
    final String dateString = dateDateFormat.format(date);

    return 'Daily challenge · $dateString';
  }

  @override
  String get guessRoundLabel => 'Round';

  @override
  String guessRoundValue(int current, int total) {
    return '$current / $total';
  }

  @override
  String get guessRoundProgressSemantic => 'Round progress';

  @override
  String get guessScoreLabel => 'Score';

  @override
  String guessTimeSemantic(int minutes, int seconds) {
    return 'Time left $minutes minutes $seconds seconds';
  }

  @override
  String get guessPhotoTip =>
      'Look at the clothing, architecture, vehicles and the texture of the photo. The place and date are revealed at the end of the round.';

  @override
  String get guessPhotoSemantic => 'Historical image to guess';

  @override
  String get guessImageLoading => 'Loading image';

  @override
  String get guessImageError => 'The image could not be loaded.';

  @override
  String get guessKindReal => 'Real archive photo';

  @override
  String get guessKindAi => 'AI recreation';

  @override
  String get guessZoomIn => 'Zoom photo in';

  @override
  String get guessZoomOut => 'Zoom photo out';

  @override
  String get guessFullscreen => 'Full screen';

  @override
  String get guessCloseFullscreen => 'Close full screen';

  @override
  String get guessHintButton => 'Hint';

  @override
  String get guessHintCost => '−500';

  @override
  String get guessHintsTitle => 'Revealed hints';

  @override
  String guessHintSemantic(int number, String title, String body) {
    return 'Hint $number: $title. $body';
  }

  @override
  String get guessSubmit => 'Submit guess';

  @override
  String get guessSubmitting => 'Submitting…';

  @override
  String get guessSelectionLabel => 'Your pick:';

  @override
  String get guessSelectionNoPin => 'no pin dropped';

  @override
  String get guessResultTitle => 'Round result';

  @override
  String get guessResultTimedOut => 'Time is up';

  @override
  String get guessResultTimedOutBody =>
      'No guess was recorded for this round; 0 points.';

  @override
  String get guessResultRoundScore => 'Round score';

  @override
  String get guessResultYear => 'Year';

  @override
  String get guessResultLocation => 'Location';

  @override
  String get guessResultHintPenalty => 'Hint penalty';

  @override
  String guessResultCorrectYear(String range) {
    return 'Correct year: $range';
  }

  @override
  String guessResultDistance(String km) {
    return 'Distance: $km km';
  }

  @override
  String get guessNextRound => 'Next round';

  @override
  String get guessFinish => 'Finish game';

  @override
  String get guessFinishedTitle => 'Game over';

  @override
  String guessFinishedBody(String score) {
    return 'Total score: $score';
  }

  @override
  String get guessLoading => 'Loading round';

  @override
  String get guessRetry => 'Try again';

  @override
  String get guessConfigErrorTitle => 'The app is not configured';
}
