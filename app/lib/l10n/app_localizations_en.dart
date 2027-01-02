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
  String get whereMapLoading => 'Loading the map';

  @override
  String get whereMapFailed => 'The map could not be loaded';

  @override
  String get whereMapRetry => 'Try again';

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
  String get errorGameNotFinished => 'This game is not finished yet.';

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
  String get guessSubmit => 'Guess';

  @override
  String get guessSubmitting => 'Submitting…';

  @override
  String get guessResultTimedOut => 'Time is up';

  @override
  String get guessResultTimedOutBody =>
      'No guess was recorded for this round; 0 points.';

  @override
  String get guessNextRound => 'Next round';

  @override
  String get guessLoading => 'Loading round';

  @override
  String get guessRetry => 'Try again';

  @override
  String get guessConfigErrorTitle => 'The app is not configured';

  @override
  String get guessCorrectAnswer => 'Correct answer';

  @override
  String guessRoundCompleted(int current, int total) {
    return 'Round $current / $total complete';
  }

  @override
  String guessScoreGain(String points) {
    return '+$points';
  }

  @override
  String guessScoreGainSemantic(String points) {
    return '$points points gained this round';
  }

  @override
  String get guessResultThisRound => 'This round';

  @override
  String get guessPointsThisRound => 'points this round';

  @override
  String get guessResultOutOf => '/ 10,000 points';

  @override
  String guessResultHintPenaltyLine(String penalty) {
    return 'Hint penalty −$penalty';
  }

  @override
  String get guessResultTimeTitle => 'Time';

  @override
  String get guessResultPlaceTitle => 'Location';

  @override
  String guessResultPartOf(String score) {
    return '$score / 5,000';
  }

  @override
  String get guessResultTimeBarSemantic => 'Time score';

  @override
  String get guessResultPlaceBarSemantic => 'Location score';

  @override
  String get guessTimelineGuess => 'Guess';

  @override
  String get guessTimelineActual => 'Actual';

  @override
  String guessYearsOff(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count years off.',
      one: '1 year off.',
    );
    return '$_temp0';
  }

  @override
  String guessYearsOffShort(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count years off',
      one: '1 year off',
    );
    return '$_temp0';
  }

  @override
  String get guessExactHitShort => 'Spot on';

  @override
  String get guessInRangeShort => 'In range';

  @override
  String get guessNoGuessShort => 'No guess';

  @override
  String get guessExactHit => 'Spot on!';

  @override
  String get guessInRange => 'You are within the correct range.';

  @override
  String get guessRecentTolerance =>
      'For recent periods the tolerance is narrower.';

  @override
  String get guessMapGuessCaption => 'Your guess';

  @override
  String get guessMapActualCaption => 'Actual';

  @override
  String guessMapCaptionWithPlace(String label, String place) {
    return '$label · $place';
  }

  @override
  String guessDistanceAway(String km) {
    return 'Your guess is about $km km from the correct location.';
  }

  @override
  String guessDistanceAwayShort(String km) {
    return '$km km away';
  }

  @override
  String guessDistancePill(String km) {
    return '≈ $km km';
  }

  @override
  String get guessNoGuess => 'No guess was made.';

  @override
  String get guessSeeResults => 'See results';

  @override
  String get guessResultHintsTitle => 'Hints for this photo';

  @override
  String guessSourceCredit(String credit) {
    return 'Source: $credit';
  }

  @override
  String guessResultSemanticFull(
    String score,
    String time,
    String location,
    String km,
    String years,
  ) {
    return 'This round $score points; time $time, location $location; your guess is $km km away. $years';
  }

  @override
  String guessResultSemanticNoGuess(
    String score,
    String time,
    String location,
  ) {
    return 'This round $score points; time $time, location $location; no guess was made.';
  }

  @override
  String get guessResultMapSemantic =>
      'Result map: your guess and the correct location';

  @override
  String get gameOverTitle => 'Game over';

  @override
  String gameOverRoundN(int n) {
    return 'Round $n';
  }

  @override
  String get gameOverKindAi => 'AI recreation';

  @override
  String get gameOverNoGuess => 'No guess';

  @override
  String gameOverYearsOff(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count years',
      one: '1 year',
    );
    return '$_temp0';
  }

  @override
  String gameOverKm(String km) {
    return '$km km';
  }

  @override
  String gameOverRowSemantic(
    int round,
    String title,
    String answerYears,
    String guess,
    String yearScore,
    String locationScore,
    String total,
  ) {
    return 'Round $round: $title, $answerYears. $guess Year $yearScore points, location $locationScore points, total $total points.';
  }

  @override
  String gameOverGuessSemantic(String year, String detail) {
    return 'Your guess $year, $detail.';
  }

  @override
  String get gameOverLoading => 'Loading game summary';

  @override
  String get gameOverModeDaily => 'Daily Challenge';

  @override
  String get gameOverModeFree => 'Free play';

  @override
  String gameOverDateLong(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat(
      'd MMMM y',
      localeName,
    );
    final String dateString = dateDateFormat.format(date);

    return '$dateString';
  }

  @override
  String gameOverDateShort(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat(
      'd MMMM',
      localeName,
    );
    final String dateString = dateDateFormat.format(date);

    return '$dateString';
  }

  @override
  String gameOverShareHeadingDaily(String date) {
    return 'PastPin · Daily · $date';
  }

  @override
  String get gameOverShareHeadingFree => 'PastPin · Free play';

  @override
  String gameOverCardSubtitle(String max, String mode) {
    return '/ $max · $mode';
  }

  @override
  String gameOverCardFooter(String site) {
    return '$site · Try it yourself';
  }

  @override
  String gameOverCardSemantic(String date, String score) {
    return 'Shareable score card: $date, $score points';
  }

  @override
  String gameOverSquareSemantic(String score) {
    return '$score points';
  }

  @override
  String get gameOverLabelYear => 'Year';

  @override
  String get gameOverLabelLocation => 'Location';

  @override
  String get gameOverCopyText => 'Copy';

  @override
  String get gameOverDownload => 'Download image';

  @override
  String get gameOverWhatsapp => 'WhatsApp';

  @override
  String get gameOverX => 'X';

  @override
  String get gameOverCopied => 'Text copied';

  @override
  String get gameOverCopyFailed => 'Could not copy the text';

  @override
  String get gameOverDownloadFailed => 'Could not download the image';

  @override
  String get gameOverShareOpenFailed => 'Could not open the share page';

  @override
  String get gameOverShareNote =>
      'The card shows no answers; your friends can still play the same photos unspoiled.';

  @override
  String get playTitle => 'Set up your game';

  @override
  String playSubtitle(String max) {
    return '5 photos, up to $max points';
  }

  @override
  String get playNavPlay => 'Play';

  @override
  String get playNavDaily => 'Daily';

  @override
  String get playEraTitle => 'Era';

  @override
  String get playEraHint => 'You can pick more than one';

  @override
  String get playEraAll => 'All eras';

  @override
  String get playRegionTitle => 'Region';

  @override
  String get playRegionHint => 'Pick one and the map zooms there';

  @override
  String get playRegionWorld => 'World';

  @override
  String get playKindTitle => 'Photo type';

  @override
  String get playKindAll => 'All';

  @override
  String get playKindReal => 'Real';

  @override
  String get playKindAi => 'AI recreation';

  @override
  String get playTimeTitle => 'Round time';

  @override
  String get playTimeNone => 'Untimed';

  @override
  String get playTime2m => '2 min';

  @override
  String get playTime1m => '1 min';

  @override
  String get playTime30s => '30 s';

  @override
  String get playSummaryTitle => 'Matching your choice';

  @override
  String get playRowEra => 'Era';

  @override
  String get playRowRegion => 'Region';

  @override
  String get playRowKind => 'Type';

  @override
  String get playRowTime => 'Time';

  @override
  String playPoolCount(String count) {
    return '$count photos match your choice.';
  }

  @override
  String get playPoolLoading => 'Counting photos';

  @override
  String get playPoolNotEnough =>
      'Not enough photos for this choice. Widen it.';

  @override
  String get playPoolError =>
      'Could not count the photos. Change your choice and try again.';

  @override
  String get playStart => 'Start game';

  @override
  String get playStarting => 'Preparing game';

  @override
  String get playOptionsError => 'Could not load the filter list.';

  @override
  String get playRetry => 'Try again';

  @override
  String get eraAncient => 'Ancient';

  @override
  String get eraAncientRange => '3000–500 BC';

  @override
  String get eraMedieval => 'Middle Ages';

  @override
  String get eraMedievalRange => '500–1500';

  @override
  String get eraEarlyModern => 'Early modern';

  @override
  String get eraEarlyModernRange => '1500–1800';

  @override
  String get eraNineteenthCentury => '19th century';

  @override
  String get eraNineteenthCenturyRange => '1800–1900';

  @override
  String get eraEarlyTwentieth => '1900–1950';

  @override
  String get eraModern => '1950–today';

  @override
  String get regionTurkey => 'Türkiye';

  @override
  String get regionEurope => 'Europe';

  @override
  String get regionMiddleEast => 'Middle East';

  @override
  String get regionAsia => 'Asia';

  @override
  String get regionAfrica => 'Africa';

  @override
  String get regionAmericas => 'Americas';

  @override
  String get regionOceania => 'Oceania';

  @override
  String dailyDateLine(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat(
      'EEEE, d MMMM',
      localeName,
    );
    final String dateString = dateDateFormat.format(date);

    return '$dateString';
  }

  @override
  String get dailyTitle => 'Daily game';

  @override
  String get dailySubtitle => 'The same 5 photos for everyone. One try a day.';

  @override
  String get dailyTileRoundsTitle => '5 photos';

  @override
  String dailyTileRoundsBody(String max) {
    return 'up to $max points';
  }

  @override
  String get dailyTileTimeTitle => '2 minutes';

  @override
  String get dailyTileTimeBody => 'for each photo';

  @override
  String get dailyTileHintsTitle => 'No hints';

  @override
  String get dailyTileHintsBody => 'equal for everyone';

  @override
  String get dailyStart => 'Start';

  @override
  String get dailyContinue => 'Continue';

  @override
  String dailyProgress(int done, int total) {
    return '$done of $total photos done';
  }

  @override
  String dailySlotSemantic(int n) {
    return 'Photo $n';
  }

  @override
  String dailySlotDoneSemantic(int n) {
    return 'Photo $n done';
  }

  @override
  String get dailyYourScore => 'Your score today';

  @override
  String get dailyShare => 'Share result';

  @override
  String get dailyViewAnswers => 'See the answers';

  @override
  String get dailyNextIn => 'Next game in';

  @override
  String dailyCountdownSemantic(String time) {
    return '$time left';
  }

  @override
  String get dailyWhileWaiting => 'Play free while you wait';

  @override
  String get dailyRetry => 'Try again';

  @override
  String get dailyLoading => 'Loading today\'s status';

  @override
  String get dailyBackToDaily => 'Back to the Daily page';

  @override
  String get loginTitle => 'Save your score';

  @override
  String get loginSubtitle =>
      'Your scores, daily streak and era results build up on your profile.';

  @override
  String get loginGoogle => 'Continue with Google';

  @override
  String get loginOr => 'or';

  @override
  String get loginEmailLabel => 'Your e-mail address';

  @override
  String get loginEmailHint => 'name@example.com';

  @override
  String get loginEmailInvalid => 'Enter a valid e-mail address.';

  @override
  String get loginSend => 'Send sign-in code';

  @override
  String get loginSending => 'Sending…';

  @override
  String loginSendCooldown(int seconds) {
    return 'Send again ($seconds s)';
  }

  @override
  String get loginNoPassword => 'No password: we e-mail you a one-time code.';

  @override
  String get loginGuestEmailNote =>
      'If the address belongs to an account, your guest games move there.';

  @override
  String get loginSentTitle => 'Code sent';

  @override
  String loginSentBody(String email) {
    return 'We sent a 6-digit code to $email. Type it here. It is valid for 15 minutes.';
  }

  @override
  String get loginCodeLabel => '6-digit code';

  @override
  String get loginCodeIncomplete => 'Enter the 6-digit code.';

  @override
  String get loginCodeSubmit => 'Sign in';

  @override
  String get loginCodeChecking => 'Checking…';

  @override
  String get loginResend => 'Send again';

  @override
  String get loginCodeBack => 'Back';

  @override
  String get authErrorInvalidCode =>
      'The code is wrong or has expired. Check it or ask for a new one.';

  @override
  String get loginUseOther => 'Use a different address';

  @override
  String get loginGuest => 'Continue as a guest';

  @override
  String get loginLegal =>
      'By continuing you agree to the Terms of Use and the Privacy Policy.';

  @override
  String get legalTerms => 'Terms of Use';

  @override
  String get legalPrivacy => 'Privacy Policy';

  @override
  String get legalKvkk => 'KVKK privacy notice';

  @override
  String get legalKvkkLead => 'How your personal data is processed:';

  @override
  String get legalOpensInNewTab => 'opens in a new tab';

  @override
  String get loginClose => 'Close';

  @override
  String get loginAlreadySignedIn => 'You are already signed in.';

  @override
  String get authCallbackWorking => 'Finishing sign-in…';

  @override
  String get authConflictTitle => 'This Google account is already registered';

  @override
  String get authConflictBody =>
      'This Google account belongs to another PastPin account. You can sign in with it instead.';

  @override
  String get authConflictWarning =>
      'Your guest games will move to this account.';

  @override
  String get authConflictSignIn => 'Sign in with this account';

  @override
  String get authConflictCancel => 'Cancel';

  @override
  String get authFailedTitle => 'Sign-in could not be completed';

  @override
  String get authBackToLogin => 'Back to sign-in';

  @override
  String get authErrorRateLimited =>
      'Too many attempts. Wait a little and try again.';

  @override
  String get authErrorInvalidEmail => 'Enter a valid e-mail address.';

  @override
  String get authErrorIdentityConflict =>
      'This account belongs to another user.';

  @override
  String get authErrorExpiredLink =>
      'This sign-in has expired or was already finished. Sign in again.';

  @override
  String get authErrorWrongBrowser =>
      'Sign-in could not be finished in this browser. Try again in the browser where you started.';

  @override
  String get authErrorCancelled => 'Sign-in was cancelled.';

  @override
  String get authErrorProviderUnavailable =>
      'This sign-in method is not available right now.';

  @override
  String get authErrorNetwork =>
      'Could not connect. Check your internet and try again.';

  @override
  String get authErrorUnknown => 'Could not sign in. Try again in a moment.';

  @override
  String get authSignIn => 'Sign in';

  @override
  String get authMenuLabel => 'Account menu';

  @override
  String get authSignOut => 'Sign out';

  @override
  String get sessionErrorMessage => 'Could not connect. Try again in a moment.';

  @override
  String get sessionRetry => 'Try again';

  @override
  String get sessionLoading => 'Connecting';

  @override
  String get captchaFailedMessage =>
      'Security check could not be completed. Reload the page and try again.';

  @override
  String get captchaScriptBlocked =>
      'The verification box could not load. Turn off your ad/tracker blocker and reload the page.';

  @override
  String get captchaChallengeTitle => 'Security check';

  @override
  String get captchaChallengeSemantic =>
      'A security check is needed. Use the box at the bottom of the screen.';

  @override
  String get errorNotAnonymous => 'This only applies to a guest session.';

  @override
  String get errorNotPermanent => 'Sign in to an account to transfer games.';

  @override
  String get errorTooManyTickets =>
      'Too many transfer requests. Try again in a moment.';

  @override
  String get errorTicketInvalid => 'Your guest games could not be transferred.';

  @override
  String mergeMoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count of your guest games were moved to your account.',
      one: '1 of your guest games was moved to your account.',
    );
    return '$_temp0';
  }

  @override
  String get mergeSkippedDaily =>
      'The daily game for the same day was not moved.';

  @override
  String get mergeFailed => 'Your guest games could not be transferred.';

  @override
  String get errorConfirmMismatch => 'The confirmation word is not right.';

  @override
  String get errorReauthRequired => 'For security you need to sign in again.';

  @override
  String get errorAdminAccount =>
      'Admin accounts cannot be deleted here. The admin role has to be removed first.';

  @override
  String get errorInvalidDisplayName =>
      'The display name must be 2–30 characters without control characters.';

  @override
  String get loginReauthTitle => 'Sign in again for security';

  @override
  String get loginReauthBody =>
      'This action needs you to confirm your identity again. After signing in you return to your profile and start the action again.';

  @override
  String get authProfile => 'Profile';

  @override
  String get accountDeleted => 'Your account was deleted.';

  @override
  String profileMemberSince(String date) {
    return 'Playing since $date';
  }

  @override
  String get profileAvatarSemantic => 'Profile picture';

  @override
  String get profileNoName => 'Player';

  @override
  String get profileSettings => 'Settings';

  @override
  String get profileSave => 'Save';

  @override
  String get profileSaving => 'Saving…';

  @override
  String get profileSaved => 'Saved.';

  @override
  String get identitySetupTitle => 'Choose your nickname and avatar';

  @override
  String get identitySetupBody =>
      'Other players will see you with this name and avatar. Keep the suggestion or change it; you can update both on your profile at any time.';

  @override
  String get identitySetupContinue => 'Continue';

  @override
  String get identitySaving => 'Saving…';

  @override
  String get identitySectionTitle => 'Nickname and avatar';

  @override
  String get identityAvatarLabel => 'Avatar';

  @override
  String identityAvatarItem(int number, int total) {
    return 'Avatar $number of $total';
  }

  @override
  String identityAvatarPreview(int number) {
    return 'Selected avatar $number';
  }

  @override
  String get identityNicknameLabel => 'Nickname';

  @override
  String get identityNicknameHint => 'e.g. Explorer Ada';

  @override
  String get identityNicknameRules =>
      '3–20 characters; letters, digits, spaces and _ . - are allowed.';

  @override
  String get identityChecking => 'Checking…';

  @override
  String get identityAvailable => 'This name is available.';

  @override
  String get identityNameTooShort => 'It must be at least 3 characters.';

  @override
  String get identityNameTooLong => 'It can be at most 20 characters.';

  @override
  String get identityNameBadCharacter =>
      'Only letters, digits, spaces and _ . - are allowed.';

  @override
  String get identityNameNoLetter => 'It must contain at least one letter.';

  @override
  String identityChangesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'You can change your nickname $count more times within 30 days.',
      one: 'You can change your nickname 1 more time within 30 days.',
      zero: 'You have no nickname changes left for now.',
    );
    return '$_temp0';
  }

  @override
  String identityNextChange(String date) {
    return 'You can change your nickname again after $date. You can change your avatar at any time.';
  }

  @override
  String get identityPublicNote =>
      'Your nickname and avatar may be visible to other players; your e-mail address is not.';

  @override
  String get errorNicknameInvalid =>
      'A nickname has 3–20 characters; letters, digits, spaces and _ . - are allowed.';

  @override
  String get errorNicknameReserved =>
      'This name cannot be used. Try another one.';

  @override
  String get errorNicknameTaken =>
      'Another player already has this name. Try another one.';

  @override
  String get errorNicknameRateLimited =>
      'You can change your nickname at most 3 times in 30 days.';

  @override
  String get errorNicknameCheckLimited =>
      'You checked too often. Wait a little and try again.';

  @override
  String get errorAvatarInvalid => 'This avatar cannot be chosen.';

  @override
  String get errorRoomNotFound => 'Room not found, or you are no longer in it.';

  @override
  String get errorPlayerNotFound => 'This player is no longer in the room.';

  @override
  String get errorNotRoomOwner => 'Only the room owner can do this.';

  @override
  String get errorRoomNotInLobby =>
      'The game has started; you can do this in the lobby.';

  @override
  String get errorRoomIsClosed => 'This room is closed.';

  @override
  String get errorNotGuest =>
      'You have an account: change your name and avatar in your profile.';

  @override
  String get errorCannotKickSelf =>
      'You cannot remove yourself; you can leave the room.';

  @override
  String get errorRoomCreateLimited =>
      'You opened too many rooms in a short time. Wait a little and try again.';

  @override
  String get errorRoomUnavailable =>
      'A room could not be opened right now. Try again.';

  @override
  String get errorNotEnoughPlayers =>
      'At least 2 connected players are needed to start.';

  @override
  String get errorRoomExpiring =>
      'This room is about to expire. Open a new one.';

  @override
  String get errorTooEarly => 'You can skip the result in a few seconds.';

  @override
  String get errorInvalidReady => 'The ready mark is not valid.';

  @override
  String get profileLanguage => 'Language';

  @override
  String get profileLanguageTr => 'Türkçe';

  @override
  String get profileLanguageEn => 'English';

  @override
  String get profileExport => 'Download my data';

  @override
  String get profileExporting => 'Preparing…';

  @override
  String get profileExported => 'Your data was downloaded.';

  @override
  String get profileExportFailed =>
      'The file could not be downloaded. Try again.';

  @override
  String get profileDelete => 'Delete my account';

  @override
  String get profileRetry => 'Try again';

  @override
  String get profileStatGames => 'Games played';

  @override
  String get profileStatAverage => 'Average score';

  @override
  String get profileStatBest => 'Best game';

  @override
  String get profileStatStreak => 'Daily streak';

  @override
  String profileStatStreakValue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String get profileStatNone => '–';

  @override
  String get profileEraTitle => 'Your results by era';

  @override
  String get profileEraSubtitle => 'Average per frame, at most 10,000';

  @override
  String get profileEraNoData => '–';

  @override
  String get profileEraGeneric =>
      'Play games from different eras and your strengths and weaknesses show up here.';

  @override
  String get profileRecentTitle => 'Recent games';

  @override
  String get profileRecentDaily => 'Daily game';

  @override
  String profileRecentFree(String filters) {
    return 'Free Play · $filters';
  }

  @override
  String profileRecentFilters(String eras, String region) {
    return '$eras, $region';
  }

  @override
  String get profileRecentOpen => 'Open the game result';

  @override
  String get profileEmptyTitle => 'No finished games yet';

  @override
  String get profileEmptyBody =>
      'Finish your first game and your stats, daily streak and results by era show up here.';

  @override
  String get profileEmptyPlay => 'Play';

  @override
  String get profileDeleteTitle => 'You are about to delete your account';

  @override
  String get profileDeleteBody =>
      'This cannot be undone. The following is deleted for good:';

  @override
  String get profileDeleteItemProfile => 'Your profile and display name';

  @override
  String get profileDeleteItemGames => 'All your games, rounds and guesses';

  @override
  String get profileDeleteItemSessions => 'Your sessions on every device';

  @override
  String profileDeletePrompt(String word) {
    return 'To confirm, type $word below.';
  }

  @override
  String get profileDeleteWord => 'DELETE';

  @override
  String get profileDeleteField => 'Confirmation word';

  @override
  String get profileDeleteConfirm => 'Delete account';

  @override
  String get profileDeleteCancel => 'Cancel';

  @override
  String get profileDeleting => 'Deleting…';

  @override
  String get profileReauthPrompt => 'Sign in again for security';

  @override
  String get errorAdminRequired => 'You need to be an admin for this.';

  @override
  String get errorMfaRequired =>
      'Two-step verification is required for the admin panel.';

  @override
  String get errorInvalidLimit => 'The page size is not valid.';

  @override
  String get errorInvalidOffset => 'The page position is not valid.';

  @override
  String get errorInvalidFilter => 'The filter is not valid.';

  @override
  String get errorInvalidQuery =>
      'The search text is not valid (at most 100 characters).';

  @override
  String get adminImageErrorGeneric => 'The image could not be saved.';

  @override
  String get adminUploadErrorGeneric =>
      'The image could not be uploaded. Try again.';

  @override
  String get adminUploadErrorWebpUnsupported =>
      'This browser cannot create WebP files. Upload the image with Chrome, Edge or Firefox.';

  @override
  String get adminUploadErrorDecodeFailed =>
      'The file could not be opened. Choose a JPEG, PNG or WebP image.';

  @override
  String get adminUploadErrorTooSmall =>
      'The image is too small: its long side must be at least 1000 pixels.';

  @override
  String get adminUploadErrorInputTooLarge =>
      'The file is too large (at most 50 MB and 100 megapixels).';

  @override
  String get adminUploadErrorUnsupported =>
      'Image upload only works in the browser.';

  @override
  String get adminUploadErrorInProgress => 'An upload is already running.';

  @override
  String get adminUploadErrorNetwork =>
      'No connection. Check your internet and try again.';

  @override
  String get adminUploadErrorAdminRequired =>
      'You must be signed in as an admin to do this.';

  @override
  String get adminUploadErrorMfaRequired =>
      'Enter your two-step verification code first.';

  @override
  String get adminUploadErrorTooManyUploads =>
      'Too many open uploads. Wait a while or clean up unfinished uploads.';

  @override
  String get adminUploadErrorInvalidFile =>
      'The prepared file did not pass validation. Try another image.';

  @override
  String get adminUploadErrorDuplicate => 'This image is already in the pool.';

  @override
  String get adminUploadErrorExpired =>
      'The upload record is invalid or expired. Upload again.';

  @override
  String get adminUploadErrorStorage =>
      'The file could not be written to storage. Try again later.';

  @override
  String get adminUploadErrorGateway =>
      'The session could not be verified (401). Sign in again; if it persists, see the verify_jwt step in the setup guide.';

  @override
  String get adminUploadErrorFunctionMissing =>
      'The upload service was not found (admin-upload may not be deployed).';

  @override
  String get adminImageErrorInvalidField =>
      'The form contains an unknown field.';

  @override
  String get adminImageErrorRequiredFieldMissing =>
      'Kind, era, region, country and internal title are required.';

  @override
  String get adminImageErrorInvalidCountry =>
      'The country code must be two capital letters (e.g. TR).';

  @override
  String get adminImageErrorInvalidInternalTitle =>
      'The internal title must be 1–200 characters.';

  @override
  String get adminImageErrorInvalidRadius =>
      'The acceptance radius must be above 0 and at most 5000 km.';

  @override
  String get adminImageErrorInvalidLocationLabel =>
      'The place name must be 1–200 characters (TR and EN).';

  @override
  String get adminImageErrorInvalidResultTitle =>
      'The title must be 1–200 characters (TR and EN).';

  @override
  String get adminImageErrorInvalidUrl =>
      'The link must start with http:// or https:// and contain no spaces.';

  @override
  String get adminImageErrorInvalidAuthor =>
      'The author must be 1–300 characters.';

  @override
  String get adminImageErrorInvalidLicense =>
      'The license is not allowed (Public Domain, CC0, CC BY x.y, CC BY-SA x.y; never NC/ND).';

  @override
  String get adminImageErrorInvalidSourceName =>
      'The source name must be 1–200 characters.';

  @override
  String get adminImageErrorInvalidAiModel =>
      'The AI model must be 1–100 characters.';

  @override
  String get adminImageErrorInvalidAiPrompt =>
      'The AI prompt must be 1–4000 characters.';

  @override
  String get adminImageErrorInvalidAiDate =>
      'The generation date must be a real day in YYYY-MM-DD format, not in the future.';

  @override
  String get adminImageErrorInvalidStory =>
      'The story must be 1–2000 characters; an English story needs the Turkish one too.';

  @override
  String get adminImageErrorInvalidTags =>
      'Tags: lower-case letters, digits and _ (2–32 characters), at most 10, no duplicates.';

  @override
  String get adminImageErrorInvalidHints =>
      'At most 3 hints; title 1–80, text 1–500 characters (TR and EN).';

  @override
  String get adminImageErrorInvalidAiChecks =>
      'The AI checks can only be ticked on AI images.';

  @override
  String get adminImageErrorKindMismatch =>
      'A real photo cannot have AI data (model, prompt, date).';

  @override
  String get adminImageErrorRegionCountryMismatch =>
      'An image from Turkey must have the region Turkey.';

  @override
  String get adminImageErrorAnswerIncomplete =>
      'The answer is incomplete: year, place, radius, place names, titles and the source or AI data go together.';

  @override
  String get adminImageErrorInvalidStatus => 'The status is not valid.';

  @override
  String get adminImageErrorInvalidUpload =>
      'The details of the uploaded file are not valid.';

  @override
  String get adminImageErrorImageNotFound => 'The image was not found.';

  @override
  String get adminImageErrorUploadInvalid =>
      'The upload cannot be used (expired, already used or not finished). Upload the file again.';

  @override
  String get adminImageErrorStaleImage =>
      'The image changed in the meantime. Reload the page and try again.';

  @override
  String get adminImageErrorImageLocked =>
      'On a published or played image, kind, era, region, year, place, radius and file cannot change. Archive it and add a new one if needed.';

  @override
  String get adminImageErrorImageInDaily =>
      'This image is in today\'s or an upcoming daily challenge and cannot be taken down.';

  @override
  String get adminImageErrorImageArchived =>
      'An archived image cannot be edited or published; restore it first.';

  @override
  String get adminImageErrorNotPublishable =>
      'The image does not meet the publishing rules yet; complete the items in the publish check.';

  @override
  String get adminImageErrorTooManyUploads =>
      'Too many uploads were started. Wait a little and try again.';

  @override
  String get adminImageErrorDuplicateImage =>
      'This file is already used by another image.';

  @override
  String get adminImageErrorConstraintViolation =>
      'A database rule refused the save (e.g. the image entered a daily set at the same moment). Reload the page and try again.';

  @override
  String get adminPanelMenu => 'Admin panel';

  @override
  String get adminBrandTag => 'Admin';

  @override
  String get adminNavLabel => 'Admin menu';

  @override
  String get adminNavImages => 'Images';

  @override
  String get adminNavDaily => 'Daily calendar';

  @override
  String get adminNavReports => 'Reported errors';

  @override
  String get adminNavStats => 'Game statistics';

  @override
  String get adminNavScoring => 'Scoring settings';

  @override
  String get adminComingSoon => 'Coming soon';

  @override
  String get adminBackToGame => 'Back to the game';

  @override
  String get adminImagesTitle => 'Image pool';

  @override
  String get adminNewImage => 'New image';

  @override
  String adminTotalCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString records in total';
  }

  @override
  String get adminColImage => 'Image';

  @override
  String get adminColKind => 'Type';

  @override
  String get adminColStatus => 'Status';

  @override
  String get adminColYears => 'Year range';

  @override
  String get adminStatusDraft => 'Draft';

  @override
  String get adminStatusReview => 'In review';

  @override
  String get adminStatusPublished => 'Published';

  @override
  String get adminNoAnswer => 'No answer';

  @override
  String get adminImagesEmpty => 'No images match these filters.';

  @override
  String get adminPagePrev => 'Previous';

  @override
  String get adminPageNext => 'Next';

  @override
  String adminPageRange(int from, int to, int total) {
    return '$from–$to of $total';
  }

  @override
  String get adminStatPublished => 'Published / target';

  @override
  String get adminStatReview => 'In review';

  @override
  String get adminStatDraft => 'Draft';

  @override
  String get adminStatDaily => 'Daily calendar filled';

  @override
  String adminStatDays(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String get adminSearchHint => 'Search title, ID or place';

  @override
  String get adminSearchLabel => 'Search images';

  @override
  String get adminFilterAllStatuses => 'All statuses';

  @override
  String get adminFilterAllKinds => 'All kinds';

  @override
  String get adminFilterStatusGroup => 'Filter by status';

  @override
  String get adminFilterKindGroup => 'Filter by kind';

  @override
  String get adminKindReal => 'Real';

  @override
  String get adminKindAi => 'AI';

  @override
  String get adminColCountry => 'Country';

  @override
  String get adminColEra => 'Era';

  @override
  String get adminColLicense => 'License';

  @override
  String get adminEdit => 'Edit';

  @override
  String get adminRetry => 'Try again';

  @override
  String get adminMfaPreparing => 'Getting ready…';

  @override
  String get adminMfaEnrollTitle => 'Set up two-step verification';

  @override
  String get adminMfaEnrollBody =>
      'Scan the QR code with your authenticator app, then type the 6-digit code from the app below. If you cannot scan it, enter the secret key into the app by hand.';

  @override
  String get adminMfaQrSemantic => 'QR code for your authenticator app';

  @override
  String get adminMfaSecretLabel => 'Secret key';

  @override
  String get adminMfaCopy => 'Copy key';

  @override
  String get adminMfaCopied => 'Key copied';

  @override
  String get adminMfaVerifyTitle => 'Verification code';

  @override
  String get adminMfaVerifyBody =>
      'Type the 6-digit code from your authenticator app to open the admin panel.';

  @override
  String get adminMfaCodeLabel => '6-digit code';

  @override
  String get adminMfaSubmit => 'Verify';

  @override
  String get adminMfaChecking => 'Verifying…';

  @override
  String get adminMfaErrorInvalid =>
      'The code is wrong or has expired. Try the current code in your app.';

  @override
  String get adminMfaErrorRate =>
      'Too many attempts. Wait a moment and try again.';

  @override
  String get adminMfaErrorExpired => 'The verification timed out. Try again.';

  @override
  String get adminMfaErrorNetwork =>
      'Could not connect. Check your internet and try again.';

  @override
  String get adminMfaErrorUnknown =>
      'The verification could not be completed. Try again in a moment.';

  @override
  String get adminMfaSetupFailed => 'Setup could not be started.';

  @override
  String adminMfaLocked(int seconds) {
    return 'You can try again in $seconds s';
  }

  @override
  String get guessMobileTabWhen => 'When?';

  @override
  String get guessMobileTabWhere => 'Where?';

  @override
  String get guessMobileTabsSemantic => 'Guess tabs';

  @override
  String get guessMobileTabWherePlaceholder => 'Drop a pin';

  @override
  String get guessMobileMapHint => 'Pinch to zoom, tap to drop a pin';

  @override
  String guessMobileMapHintWithPin(String coords) {
    return 'Pinch to zoom, tap to drop a pin · $coords';
  }

  @override
  String get guessMobileHintsButton => 'Hints';

  @override
  String guessMobileHintsButtonCount(int count) {
    return 'Hints, $count revealed';
  }

  @override
  String get guessHintsSheetTitle => 'Hints';

  @override
  String guessHintsSheetEmpty(String points) {
    return 'You have not revealed a hint yet. Each hint costs $points points.';
  }

  @override
  String get guessHintsSheetNone => 'You did not reveal a hint this round.';

  @override
  String get guessHintsSheetNext => 'Reveal next hint';

  @override
  String guessHintsSheetNextCost(String points) {
    return '−$points points';
  }

  @override
  String get guessHintsSheetClose => 'Close hints';

  @override
  String get guessMobileTimeLabel => 'Time';

  @override
  String get guessMobilePlaceLabel => 'Place';

  @override
  String guessMobilePlaceLabelKm(String km) {
    return 'Place · $km km';
  }

  @override
  String guessMobileYearsOff(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count years off',
      one: '1 year off',
    );
    return '$_temp0';
  }

  @override
  String get guessMobileYearExact => 'Exact hit';

  @override
  String get guessMobileYearInRange => 'In range';

  @override
  String guessMobileKm(String km) {
    return '$km km';
  }

  @override
  String get guessMobileHintPenaltyLabel => 'Hint';

  @override
  String get adminFormTitleNew => 'New image';

  @override
  String get adminFormBreadcrumbLabel => 'Page path';

  @override
  String get adminFormSaveDraft => 'Save as draft';

  @override
  String get adminFormSaving => 'Saving…';

  @override
  String get adminFormToReview => 'Send for review';

  @override
  String get adminFormPublish => 'Publish';

  @override
  String get adminFormSavedNotice => 'Draft saved.';

  @override
  String get adminFormSectionBasics => 'Basics';

  @override
  String get adminFormSectionTime => 'Time';

  @override
  String get adminFormSectionSource => 'Source and licence';

  @override
  String get adminFormTimeDescription =>
      'BC years are entered as astronomical numbers: 1 BC = 0, 500 BC = −499.';

  @override
  String get adminFormFieldTitle => 'Title';

  @override
  String get adminFormFieldTitleHelp => 'Players do not see it';

  @override
  String get adminFormFieldKind => 'Image type';

  @override
  String get adminFormKindReal => 'Real photograph';

  @override
  String get adminFormKindAi => 'AI recreation';

  @override
  String get adminFormFieldEra => 'Era';

  @override
  String get adminFormFieldRegion => 'Region';

  @override
  String get adminFormFieldCountry => 'Country';

  @override
  String get adminFormFieldCountryHelp => 'Two-letter country code, e.g. TR';

  @override
  String get adminFormSelectHint => 'Select…';

  @override
  String get adminFormFieldYearMin => 'Earliest year';

  @override
  String get adminFormFieldYearMax => 'Latest year';

  @override
  String get adminFormFieldSourceUrl => 'Source link';

  @override
  String get adminFormFieldSourceName => 'Source name';

  @override
  String get adminFormFieldAuthor => 'Author';

  @override
  String get adminFormFieldLicense => 'Licence';

  @override
  String get adminFormLicenseOther => 'Other…';

  @override
  String get adminFormFieldLicenseOther => 'Licence name';

  @override
  String get adminFormPreviewLabel => 'Image preview';

  @override
  String get adminFormEmptyImage => 'No image chosen yet';

  @override
  String get adminFormPickImage => 'Choose image';

  @override
  String get adminFormChangeImage => 'Change image';

  @override
  String get adminFormPreparing => 'Preparing and uploading…';

  @override
  String get adminFormChecksTitle => 'File checks';

  @override
  String get adminFormChecksEmpty => 'Shown here once an image is chosen.';

  @override
  String get adminFormCheckPassed => 'Passed';

  @override
  String get adminFormCheckFailed => 'Not passed';

  @override
  String adminFormCheckSize(int width, int height) {
    return 'Size: $width × $height px';
  }

  @override
  String get adminFormCheckFormat =>
      'WebP; EXIF, location and colour profile removed';

  @override
  String get adminFormCheckThumb => 'Thumbnail (480 px) ready';

  @override
  String adminFormCheckBytes(String full, String thumb) {
    return 'File size: full $full, thumbnail $thumb';
  }

  @override
  String get adminFormCheckDraftMin => 'Long side at least 1000 px for a draft';

  @override
  String get adminFormCheckPublishMin =>
      'Long side at least 1600 px to publish';

  @override
  String get adminFormCoreLocked =>
      'To change this, archive it and add a new one.';

  @override
  String get adminFormReload => 'Reload';

  @override
  String get adminFormUnsavedTitle => 'You have unsaved changes';

  @override
  String get adminFormUnsavedBody =>
      'If you leave this page your changes are lost.';

  @override
  String get adminFormLeave => 'Leave without saving';

  @override
  String get adminFormStay => 'Stay on page';

  @override
  String get adminStatusArchived => 'Archived';

  @override
  String get adminFormToDraft => 'Move to draft';

  @override
  String get adminFormArchive => 'Archive';

  @override
  String get adminFormRestore => 'Move to draft (restore)';

  @override
  String get adminFormPublishCheckTitle => 'Publish check';

  @override
  String get adminFormPublishCheckStale =>
      'Based on the saved version; unsaved changes are not counted.';

  @override
  String get adminPublishProblemArchived => 'Image is not archived';

  @override
  String get adminPublishProblemAnswer => 'Answer (year, place, source) saved';

  @override
  String get adminPublishProblemHints => 'Exactly 3 hint cards saved';

  @override
  String get adminPublishProblemStory => 'Turkish story written';

  @override
  String get adminPublishProblemResolution => 'Long side at least 1600 px';

  @override
  String get adminPublishProblemLicense =>
      'Licence is an allowed one (Public Domain, CC0, CC BY, CC BY-SA)';

  @override
  String get adminPublishProblemAiChecks =>
      'All three historical checks ticked (AI)';

  @override
  String get adminPublishProblemArchivedBad =>
      'Image is archived; move it to draft first';

  @override
  String get adminPublishProblemAnswerBad =>
      'Answer missing: no saved answer yet';

  @override
  String get adminPublishProblemHintsBad => 'Exactly 3 hint cards are required';

  @override
  String get adminPublishProblemStoryBad => 'Turkish story missing';

  @override
  String get adminPublishProblemResolutionBad =>
      'Resolution too low: long side under 1600 px';

  @override
  String get adminPublishProblemLicenseBad =>
      'Licence is not in the allowed list';

  @override
  String get adminPublishProblemAiChecksBad =>
      'All three historical checks must be ticked';

  @override
  String adminFormPublishBlockedNote(Object reasons) {
    return 'To publish: $reasons';
  }

  @override
  String get adminFormPublishBlockedDirty =>
      'Save your changes as a draft before publishing.';

  @override
  String get adminFormPublishBlockedDaily =>
      'It is in today\'s or an upcoming daily challenge and cannot be taken down.';

  @override
  String get adminFormSaveFirstTitle => 'Save first';

  @override
  String get adminFormSaveFirstBody =>
      'There are unsaved changes. Press \"Save as draft\", then change the status.';

  @override
  String get adminFormOk => 'OK';

  @override
  String get adminFormCancel => 'Cancel';

  @override
  String get adminFormArchiveConfirmTitle => 'Archive this image?';

  @override
  String get adminFormArchiveConfirmBody =>
      'An archived image leaves the game, cannot be edited and cannot be published. You can undo it with \"Move to draft\".';

  @override
  String get adminFormArchiveConfirmBodyPublished =>
      'This image is published right now; archiving removes it from the game and players will no longer see it. It cannot be edited; \"Move to draft\" undoes it.';

  @override
  String get adminFormToDraftConfirmTitle => 'Take this image down?';

  @override
  String get adminFormToDraftConfirmBody =>
      'This image is published right now; moving it to draft removes it from the game and players will no longer see it. Publishing it again checks the publish rules again.';

  @override
  String get adminFormArchivedNotice =>
      'This image is archived: it cannot be edited and does not appear in the game. To edit it, first use \"Move to draft (restore)\".';

  @override
  String get adminFormConflictNotice =>
      'This image changed elsewhere while you were editing. Your unsaved changes cannot be applied.';

  @override
  String get adminFormReloadConfirmTitle => 'Reload?';

  @override
  String get adminFormReloadConfirmBody =>
      'If you reload, your unsaved changes are lost.';

  @override
  String get adminFormReloadConfirm => 'Reload and discard changes';

  @override
  String get adminFormStatusChanged => 'Status updated.';

  @override
  String get adminFormStatusChanging => 'Updating…';

  @override
  String adminFormCheckRatio(int percent) {
    return 'Cropped to the 3:2 game frame: about $percent% of the image is visible';
  }

  @override
  String get adminFormCheckRatioOk => 'Ratio fits the game frame (3:2)';

  @override
  String get adminFormIssueTitleRequired => 'The title cannot be empty.';

  @override
  String get adminFormIssueTitleTooLong =>
      'The title can have at most 200 characters.';

  @override
  String get adminFormIssueEraRequired => 'Choose an era.';

  @override
  String get adminFormIssueRegionRequired => 'Choose a region.';

  @override
  String get adminFormIssueCountryFormat =>
      'Type two capital letters, e.g. TR.';

  @override
  String get adminFormIssueCountryRegion =>
      'TR images must be in the Turkey region.';

  @override
  String get adminFormIssueYearNotNumber =>
      'The year must be a whole number (minus sign for BC).';

  @override
  String get adminFormIssueYearRange =>
      'The year must be between −9999 and 2100.';

  @override
  String get adminFormIssueYearOrder =>
      'The earliest year cannot be after the latest year.';

  @override
  String get adminFormIssueUrlFormat =>
      'Enter an address starting with http:// or https://.';

  @override
  String get adminFormIssueTooLong => 'The text is too long.';

  @override
  String get adminFormSectionLocation => 'Location';

  @override
  String get adminFormLocationDescription =>
      'Click the map or type latitude and longitude';

  @override
  String get adminFormMapLabel => 'Answer location map';

  @override
  String get adminFormFieldLat => 'Latitude';

  @override
  String get adminFormFieldLng => 'Longitude';

  @override
  String get adminFormFieldRadius => 'Accepted radius (km)';

  @override
  String adminFormRadiusTitle(String km) {
    return 'Accepted radius: $km km';
  }

  @override
  String get adminFormRadiusSlider => 'Accepted radius slider (1–100 km)';

  @override
  String get adminFormRadiusHelp =>
      'Guesses inside this radius get full points. 1 km suits a town square, 50 km a vague rural scene.';

  @override
  String get adminFormShownTexts => 'Texts shown to the player';

  @override
  String get adminFormFieldLocationLabelTr => 'Place name (TR)';

  @override
  String get adminFormFieldLocationLabelEn => 'Place name (EN)';

  @override
  String get adminFormFieldResultTitleTr => 'Answer title (TR)';

  @override
  String get adminFormFieldResultTitleEn => 'Answer title (EN)';

  @override
  String get adminFormFieldLocationLabelHelp =>
      'Shown next to the true location after the round, e.g. Galata Bridge, Istanbul';

  @override
  String get adminFormFieldResultTitleHelp =>
      'Shown as the “Correct answer” title after the round';

  @override
  String get adminFormIssueCoordinateNotNumber =>
      'Enter a number, e.g. 41.0136.';

  @override
  String get adminFormIssueLatitudeRange =>
      'Latitude must be between −90 and 90.';

  @override
  String get adminFormIssueLongitudeRange =>
      'Longitude must be between −180 and 180.';

  @override
  String get adminFormIssueRadiusNotNumber => 'The radius must be a number.';

  @override
  String get adminFormIssueRadiusRange =>
      'The radius must be above 0 and at most 5000 km.';

  @override
  String get adminFormIssueAnswerRequired => 'This field is required.';

  @override
  String adminFormAnswerMissing(String parts) {
    return 'The answer is not saved yet; the draft fields are. Missing: $parts.';
  }

  @override
  String get adminFormFieldAiModel => 'Model';

  @override
  String get adminFormFieldAiDate => 'Generation date';

  @override
  String get adminFormFieldAiDateHelp =>
      'As YYYY-MM-DD (e.g. 2026-03-14); earliest 2000-01-01.';

  @override
  String get adminFormFieldAiPrompt => 'Prompt';

  @override
  String get adminFormAiChecksLegend =>
      'Historical check (required before publishing)';

  @override
  String get adminFormAiCheckClothing => 'Clothing fits the period';

  @override
  String get adminFormAiCheckArchitecture => 'Architecture fits the period';

  @override
  String get adminFormAiCheckObjectsText =>
      'Vehicles, objects and writing fit the period';

  @override
  String get adminFormSectionHints => 'Hint cards';

  @override
  String get adminFormHintsNote => 'Shown on the result screen';

  @override
  String adminFormHintCard(int n) {
    return 'Hint $n';
  }

  @override
  String get adminFormHintTitleTr => 'Title (TR)';

  @override
  String get adminFormHintTitleEn => 'Title (EN)';

  @override
  String get adminFormHintBodyTr => 'Text (TR)';

  @override
  String get adminFormHintBodyEn => 'Text (EN)';

  @override
  String get adminFormSectionStory => 'Story';

  @override
  String get adminFormStoryNote => 'Meant to be shown after the round';

  @override
  String get adminFormFieldStoryTr => 'Story (TR)';

  @override
  String get adminFormFieldStoryEn => 'Story (EN)';

  @override
  String get adminFormFieldStoryUrl => 'Story source link';

  @override
  String get adminFormSectionTags => 'Tags';

  @override
  String get adminFormTagsNote => 'Up to 10; lower-case letters, digits and _';

  @override
  String get adminFormFieldTag => 'New tag';

  @override
  String get adminFormTagAdd => 'Add';

  @override
  String adminFormTagRemove(String tag) {
    return 'Remove the tag $tag';
  }

  @override
  String adminFormTagsCount(int n) {
    return '$n / 10 tags';
  }

  @override
  String get adminFormTagIssueEmpty => 'Type letters or digits for the tag.';

  @override
  String get adminFormTagIssueLength => 'A tag must be 2–32 characters.';

  @override
  String get adminFormTagIssueDuplicate => 'This tag is already added.';

  @override
  String get adminFormTagIssueFull => 'At most 10 tags can be added.';

  @override
  String get adminFormIssueAiDateFormat =>
      'The date must be a real day as YYYY-MM-DD.';

  @override
  String get adminFormIssueAiDateRange =>
      'The date must be between 2000-01-01 and tomorrow.';

  @override
  String get adminFormIssueStoryNeedsTr =>
      'An English story needs the Turkish one too.';

  @override
  String get adminFormIssueHintIncomplete =>
      'Every hint card you start needs all four fields (title and text, TR and EN).';

  @override
  String get adminFormIssueHintGap =>
      'Fill the hint cards in order; do not leave an empty card before a filled one.';

  @override
  String get adminFormIssueTagsTooMany => 'At most 10 tags.';

  @override
  String get adminFormIssueLicenseNotAllowed =>
      'This licence is not accepted (Public Domain, CC0, CC BY, CC BY-SA).';

  @override
  String adminFormAnswerInvalid(String parts) {
    return 'The answer was not saved: $parts invalid.';
  }

  @override
  String get adminBulkOpen => 'Bulk import';

  @override
  String get adminBulkTitle => 'Bulk import';

  @override
  String get adminBulkBreadcrumb => 'Bulk import';

  @override
  String get adminBulkIntro =>
      'Choose a CSV file and the images. Rows are added as DRAFTS; publishing is always done from the image form.';

  @override
  String get adminBulkHelp =>
      'For era and region you can type the database code or the shown name (Turkish or English). The file name matches the \"file\" column (case does not matter). Separate tags with \"|\". At most 100 rows and 100 images at a time.';

  @override
  String get adminBulkStepCsv => '1. CSV file';

  @override
  String get adminBulkPickCsv => 'Choose CSV';

  @override
  String get adminBulkStepFiles => '2. Image files';

  @override
  String get adminBulkPickFiles => 'Choose images';

  @override
  String get adminBulkTemplate => 'Download blank CSV template';

  @override
  String adminBulkCsvChosen(String name) {
    return 'CSV: $name';
  }

  @override
  String adminBulkFilesChosen(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count images chosen',
      one: '1 image chosen',
      zero: 'No images chosen',
    );
    return '$_temp0';
  }

  @override
  String get adminBulkMeasuring => 'Reading image sizes…';

  @override
  String get adminBulkPoolLoading => 'Scanning the pool for duplicates…';

  @override
  String get adminBulkPoolPartial =>
      'The pool was only partly scanned (first 5,000 records); the duplicate check may miss some.';

  @override
  String get adminBulkPoolFailed =>
      'The pool could not be scanned; duplicates are not checked.';

  @override
  String get adminBulkLoadFailed =>
      'The era and region lists could not be read, so the CSV was not analysed. Try again.';

  @override
  String get adminBulkProblemNotUtf8 =>
      'The CSV could not be read as UTF-8. Save the file as UTF-8.';

  @override
  String get adminBulkProblemMalformed =>
      'The CSV is malformed (an unclosed or misplaced quote).';

  @override
  String get adminBulkProblemNoHeader =>
      'The CSV is empty: there is no header row.';

  @override
  String get adminBulkProblemFileColumn =>
      'The header row has no \"file\" column.';

  @override
  String get adminBulkProblemDuplicateColumn =>
      'The header row repeats a column.';

  @override
  String get adminBulkProblemTooManyRows =>
      'The CSV can have at most 100 rows; split the file into groups.';

  @override
  String get adminBulkProblemTooManyFiles =>
      'At most 100 images can be chosen; split them into groups.';

  @override
  String get adminBulkProblemNoRows => 'The CSV has no data rows.';

  @override
  String adminBulkUnknownColumns(String columns) {
    return 'Unknown columns were ignored: $columns';
  }

  @override
  String adminBulkUnusedFiles(int count, String names) {
    return '$count chosen images are not named in the CSV: $names';
  }

  @override
  String adminBulkSummary(int ready, int warnings, int errors) {
    return '$ready ready · $warnings warnings · $errors errors';
  }

  @override
  String get adminBulkStatusReady => 'Ready';

  @override
  String get adminBulkStatusWarning => 'Warning';

  @override
  String get adminBulkStatusError => 'Error';

  @override
  String get adminBulkStatusRunning => 'Uploading';

  @override
  String get adminBulkStatusAdded => 'Added';

  @override
  String get adminBulkStatusFailed => 'Failed';

  @override
  String get adminBulkColRow => 'Row';

  @override
  String get adminBulkColFile => 'File';

  @override
  String get adminBulkColTitle => 'Internal title';

  @override
  String get adminBulkColStatus => 'Status';

  @override
  String get adminBulkColDetails => 'Details';

  @override
  String get adminBulkSelectAll => 'Select all';

  @override
  String adminBulkStart(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Add $count rows as drafts',
      one: 'Add 1 row as a draft',
    );
    return '$_temp0';
  }

  @override
  String get adminBulkCancel => 'Cancel';

  @override
  String get adminBulkCancelling => 'Stopping… (the current row finishes)';

  @override
  String get adminBulkReport => 'Download report CSV';

  @override
  String get adminBulkOpenImage => 'Open';

  @override
  String get adminBulkProgressLabel => 'Import progress';

  @override
  String adminBulkProgress(int done, int total) {
    return '$done / $total';
  }

  @override
  String adminBulkFinished(int done, int failed) {
    return '$done added, $failed failed.';
  }

  @override
  String get adminBulkStopLimit =>
      'The upload limit is reached (1,000 per hour, 200 open at a time). Continue later with the same selection. Open reservations of uploads that created no record free up after 24 hours.';

  @override
  String get adminBulkStopAuth =>
      'The session or admin verification dropped. Sign in again and continue.';

  @override
  String get adminBulkOrphan =>
      'The file was uploaded but no record was created (orphan upload).';

  @override
  String get adminBulkLeaveTitle => 'The import is running';

  @override
  String get adminBulkLeaveBody =>
      'If you leave now the remaining rows are not added.';

  @override
  String get adminBulkLeave => 'Leave';

  @override
  String get adminBulkStay => 'Stay';

  @override
  String get adminBulkSaveFailed => 'The file could not be downloaded.';

  @override
  String get adminBulkIssueFileMissingCell => 'The file name is empty.';

  @override
  String get adminBulkIssueFileNotFound => 'No chosen image has this name.';

  @override
  String get adminBulkIssueFileAmbiguous =>
      'More than one chosen image has this name.';

  @override
  String get adminBulkIssueFileDuplicate =>
      'This file is named in another CSV row too.';

  @override
  String get adminBulkIssueUnknownEra =>
      'Unknown era (type the code or the shown name).';

  @override
  String get adminBulkIssueUnknownRegion =>
      'Unknown region (type the code or the shown name).';

  @override
  String get adminBulkIssueInvalidKind => '\"kind\" must be real or ai.';

  @override
  String get adminBulkIssueInvalidBoolean =>
      'Must be true or false (or empty).';

  @override
  String get adminBulkIssueInvalidTag => 'Invalid tag (2–32 characters).';

  @override
  String adminBulkIssueTooSmall(String size) {
    return 'Too small ($size): the long side must be at least 1000 pixels.';
  }

  @override
  String get adminBulkIssueSourceTooLarge => 'The file is larger than 50 MB.';

  @override
  String adminBulkIssueBelowPublish(String size) {
    return '$size: publishing needs a long side of 1600 pixels.';
  }

  @override
  String adminBulkIssueRatio(String percent) {
    return 'Cropped in the game\'s 3:2 frame, about $percent% stays visible.';
  }

  @override
  String get adminBulkIssueSizeUnknown =>
      'The size could not be read; it is checked while uploading.';

  @override
  String adminBulkIssueAnswerIncomplete(String columns) {
    return 'The answer is incomplete: only the draft fields are added. Missing: $columns';
  }

  @override
  String adminBulkIssueIgnoredAi(String columns) {
    return 'AI fields are ignored on a real photo: $columns';
  }

  @override
  String adminBulkIssueIgnoredSource(String columns) {
    return 'Source fields are ignored on an AI image: $columns';
  }

  @override
  String get adminBulkIssuePoolTitle =>
      'The pool already has this internal title.';

  @override
  String get adminBulkIssuePoolUrl => 'The pool already has this source link.';

  @override
  String get adminBulkIssueCsvTitle =>
      'This internal title is in another CSV row too.';

  @override
  String get adminBulkIssueCsvUrl =>
      'This source link is in another CSV row too.';

  @override
  String adminBulkColumnLine(String column, String text) {
    return '$column: $text';
  }

  @override
  String get resultStoryTitle => 'Story';

  @override
  String get resultStoryReadMore => 'Read more';

  @override
  String get resultStoryClose => 'Close';

  @override
  String get resultStorySource => 'Source';

  @override
  String get tourHelpButton => 'How to play?';

  @override
  String tourStepOf(int current, int total) {
    return 'Step $current/$total';
  }

  @override
  String tourStepSemantic(int current, int total, String title, String body) {
    return 'Step $current/$total: $title. $body';
  }

  @override
  String get tourNext => 'Next';

  @override
  String get tourBack => 'Back';

  @override
  String get tourSkip => 'Skip tour';

  @override
  String get tourStart => 'Start';

  @override
  String get tourStep1Title => 'Look closely at the photo';

  @override
  String get tourStep1Body =>
      'Clothes, vehicles and buildings are clues to the year and the place.';

  @override
  String get tourStep2Title => 'Mark the place on the map';

  @override
  String get tourStep2Body =>
      'Tap or click the map to drop a pin where the photo was taken.';

  @override
  String get tourStep3Title => 'Pick the year';

  @override
  String get tourStep3Body =>
      'Set the year with the slider or the buttons. BC years work too.';

  @override
  String get tourStep4Title => 'Send your guess';

  @override
  String get tourStep4Body =>
      'The closer you are in year and place, the more points you get.';

  @override
  String get adminImageErrorInvalidIds =>
      'The selection to delete is not valid.';

  @override
  String get adminImageErrorImageNotDeletable =>
      'Only drafts that were never published and are not archived can be deleted.';

  @override
  String get adminImageErrorImageInUse =>
      'This image was used in a game or a daily set; it cannot be deleted.';

  @override
  String get adminDeleteSelectAll => 'Select all drafts';

  @override
  String adminDeleteSelectRow(String title) {
    return 'Select image $title';
  }

  @override
  String adminDeleteSelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString selected';
  }

  @override
  String get adminDeleteSelected => 'Delete selected';

  @override
  String get adminDeleteClearSelection => 'Clear selection';

  @override
  String get adminDeleteConfirmTitle => 'Delete drafts?';

  @override
  String adminDeleteConfirmBody(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString drafts will be deleted permanently. This cannot be undone.',
      one: '1 draft will be deleted permanently. This cannot be undone.',
    );
    return '$_temp0';
  }

  @override
  String get adminDeleteConfirmAction => 'Delete permanently';

  @override
  String adminDeleteDone(int deleted) {
    final intl.NumberFormat deletedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String deletedString = deletedNumberFormat.format(deleted);

    String _temp0 = intl.Intl.pluralLogic(
      deleted,
      locale: localeName,
      other: '$deletedString drafts deleted.',
      one: '1 draft deleted.',
    );
    return '$_temp0';
  }

  @override
  String adminDeletePartial(int deleted, int skipped) {
    final intl.NumberFormat deletedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String deletedString = deletedNumberFormat.format(deleted);
    final intl.NumberFormat skippedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String skippedString = skippedNumberFormat.format(skipped);

    return '$deletedString deleted, $skippedString could not be deleted.';
  }

  @override
  String get adminDeleteNone => 'No draft could be deleted.';

  @override
  String get adminDeleteBusy => 'Deleting…';

  @override
  String get adminPublishSelected => 'Publish selected';

  @override
  String get adminPublishConfirmTitle => 'Publish drafts?';

  @override
  String adminPublishConfirmBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count drafts will be published one by one and start appearing in the game. Those that do not meet the publishing rules stay drafts.',
      one: '1 draft will be published and start appearing in the game. If it does not meet the publishing rules it stays a draft.',
    );
    return '$_temp0';
  }

  @override
  String get adminPublishConfirmAction => 'Publish';

  @override
  String get adminPublishProgressLabel => 'Publishing progress';

  @override
  String adminPublishProgress(int done, int total) {
    return '$done / $total';
  }

  @override
  String get adminPublishStop => 'Stop';

  @override
  String get adminPublishStopping => 'Stopping… (the current image finishes)';

  @override
  String adminPublishDone(int done) {
    return '$done published.';
  }

  @override
  String adminPublishPartial(int done, int failed) {
    return '$done published, $failed could not be published.';
  }

  @override
  String adminPublishUntried(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count images were not tried and stay selected.',
      one: '1 image was not tried and stays selected.',
    );
    return '$_temp0';
  }

  @override
  String get adminFormDelete => 'Delete permanently';

  @override
  String get guessFitAll => 'Show all';

  @override
  String get guessFitFill => 'Fill screen';

  @override
  String get guessHintsPanelTitle => 'Hints';

  @override
  String get guessHintsCollapse => 'Collapse hints';

  @override
  String get guessHintsExpand => 'Expand hints';

  @override
  String get guessMapShrink => 'Shrink map';

  @override
  String get guessMapDone => 'Done';

  @override
  String guessRoundBoxesSemantic(int current, int total) {
    return 'Round $current of $total';
  }

  @override
  String get guessScoreShort => 'Score';

  @override
  String guessScoreSemantic(String score) {
    return 'Total score $score';
  }

  @override
  String guessHintAction(int points) {
    return 'Reveal a hint, $points points';
  }

  @override
  String guessYearFlapSemantic(String year) {
    return 'Chosen year $year';
  }

  @override
  String get guessMapHintClick => 'Click the map to drop your pin';

  @override
  String get guessMapHintTap => 'Tap the map to drop your pin';

  @override
  String guessResultHintPenaltyShort(String penalty) {
    return 'Hint −$penalty';
  }

  @override
  String get guessMobileMapExpand => 'Open the map full screen';

  @override
  String get playPoolCaption => 'photos match';

  @override
  String get playPhotosLink => 'Photos';

  @override
  String get dailyTodayLeft => 'Time left for today\'s game';

  @override
  String get dailyPlayFree => 'Play free';

  @override
  String get dailyDoneTitle => 'That is it for today';

  @override
  String dailyFrame(int n) {
    return 'Photo $n';
  }

  @override
  String dailyBestFrame(int n, String score) {
    return 'Your best was photo $n: $score points.';
  }

  @override
  String get dailyTomorrow => '5 new photos tomorrow.';

  @override
  String gameOverOutOf(String max) {
    return 'Out of $max';
  }

  @override
  String gameOverSummaryBest(String max, String best) {
    return 'Out of $max · Best frame $best';
  }

  @override
  String gameOverSummaryBestHardest(String max, String best, String hardest) {
    return 'Out of $max · Best frame $best, hardest $hardest';
  }

  @override
  String get gameOverPlayAgain => 'Play again';

  @override
  String get gameOverSaveScore => 'Save your score';

  @override
  String gameOverYouSaid(String year, String detail) {
    return 'You said $year · $detail';
  }

  @override
  String get gameOverSpotOn => 'spot on';

  @override
  String get gameOverStory => 'Its story';

  @override
  String gameOverStorySemantic(String title) {
    return '$title: its story';
  }

  @override
  String get gameOverDownloadShort => 'Download';

  @override
  String get gameOverScoreCardTitle => 'Your score card';

  @override
  String get gameOverFramesSemantic => 'The frames you played';

  @override
  String profileEraBest(String best) {
    return 'Your strongest era: $best.';
  }

  @override
  String profileEraWorst(String worst) {
    return 'A few games from $worst would raise your average.';
  }

  @override
  String get profileEditIdentity => 'Change your name and avatar';

  @override
  String get profileClose => 'Close';

  @override
  String get legalTermsShort => 'Terms';

  @override
  String get legalPrivacyShort => 'Privacy';

  @override
  String get legalKvkkShort => 'KVKK';

  @override
  String get loginFilmTitle => 'Don\'t lose your games';

  @override
  String get roomNav => 'With friends';

  @override
  String get roomCreateTitle => 'Create a room';

  @override
  String get roomCreateSubtitle =>
      'Up to 10 people, the same 5 photos for everyone';

  @override
  String get roomCreate => 'Create the room';

  @override
  String get roomCreating => 'Creating the room';

  @override
  String get roomTime30s => '30 seconds';

  @override
  String get roomTime1m => '1 minute';

  @override
  String get roomTime2m => '2 minutes';

  @override
  String get roomKindAiShort => 'AI';

  @override
  String get roomFewPhotos => 'Not enough photos for this choice. Widen it.';

  @override
  String get roomCodeTitle => 'Have a code?';

  @override
  String get roomCodeHint => 'Type the 6 characters your friend sent';

  @override
  String get roomCodeRejected => 'Codes never contain that character';

  @override
  String get roomCodeField => 'Room code, 6 characters';

  @override
  String get roomEnter => 'Join the room';

  @override
  String get roomLookTitle => 'This is how you will look';

  @override
  String get roomNameLabel => 'Your name in the room';

  @override
  String get roomChangeAvatar => 'Change avatar';

  @override
  String get roomChange => 'Change';

  @override
  String get roomFromProfile => 'From your profile';

  @override
  String get roomLobby => 'Lobby';

  @override
  String roomLobbyCount(int max, String here, String ready) {
    return '$here of $max are here, $ready ready';
  }

  @override
  String roomLobbyCountNoneReady(int max, String here) {
    return '$here of $max are here, nobody is ready yet';
  }

  @override
  String roomLobbyHere(int here) {
    String _temp0 = intl.Intl.pluralLogic(
      here,
      locale: localeName,
      other: '$here people are here',
      one: '1 person is here',
    );
    return '$_temp0';
  }

  @override
  String roomLobbyReady(String ready) {
    return '$ready ready';
  }

  @override
  String get roomCodeLabel => 'Room code';

  @override
  String get roomCopyLink => 'Copy the link';

  @override
  String get roomLinkCopied => 'Link copied';

  @override
  String get roomLinkCopyFailed =>
      'The link could not be copied. Share the code instead.';

  @override
  String get roomWhatsApp => 'Share on WhatsApp';

  @override
  String get roomWhatsAppShort => 'WhatsApp';

  @override
  String roomInvite(String code, String link) {
    return 'Join my room on PastPin! Code: $code $link';
  }

  @override
  String get roomShowQr => 'Show the QR code';

  @override
  String get roomQr => 'QR code';

  @override
  String get roomClose => 'Close';

  @override
  String get roomStatusOwner => 'Host';

  @override
  String get roomStatusReady => 'Ready';

  @override
  String get roomStatusGuest => 'Guest';

  @override
  String get roomStatusWaiting => 'Not ready';

  @override
  String get roomStatusOffline => 'Offline';

  @override
  String get roomYou => 'You';

  @override
  String get roomInviteSeat => 'Invite a friend';

  @override
  String get roomInviteSeatShort => 'Invite';

  @override
  String get roomInviteSeatSemantic => 'Empty seat, copy the link';

  @override
  String get roomSettingsTitle => 'Game settings';

  @override
  String get roomSettingsShort => 'Settings';

  @override
  String get roomSettingsChanged => 'The settings changed.';

  @override
  String get roomSave => 'Save';

  @override
  String get roomSaving => 'Saving';

  @override
  String get roomCancel => 'Cancel';

  @override
  String get roomStart => 'Start the game';

  @override
  String get roomStartNote => 'You do not have to wait for everyone';

  @override
  String get roomStartNeedsTwo => 'At least 2 players are needed';

  @override
  String get roomReady => 'I\'m ready';

  @override
  String get roomNotReady => 'I\'m not ready';

  @override
  String get roomLeave => 'Leave the room';

  @override
  String get roomLeaveShort => 'Leave';

  @override
  String roomNameNotUsed(String name, String current) {
    return '\"$name\" cannot be used in this room. For now you are $current.';
  }

  @override
  String get roomNowOwner => 'You are the host now.';

  @override
  String roomKickSemantic(String name) {
    return 'Remove $name';
  }

  @override
  String get roomEditMe => 'Change your name and avatar';

  @override
  String roomKickTitle(String name) {
    return 'Remove $name from the room?';
  }

  @override
  String get roomKickBody => 'They cannot come back to this room.';

  @override
  String get roomKickConfirm => 'Remove';

  @override
  String get roomIdentityTitle => 'Your name and avatar in the room';

  @override
  String get roomIdentityName => 'Your name in the room';

  @override
  String get roomConnecting => 'Entering the room';

  @override
  String get roomReconnecting => 'Connection lost, reconnecting';

  @override
  String get roomNotFoundTitle => 'We could not find this room';

  @override
  String get roomNotFoundBody =>
      'The code may be wrong, or the room has closed.';

  @override
  String get roomFullTitle => 'The room is full';

  @override
  String get roomFullBody =>
      'There are 10 people in this room. You can join when somebody leaves.';

  @override
  String get roomAttemptsTitle => 'Wait a moment';

  @override
  String roomAttemptsMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes',
      one: '1 minute',
    );
    return 'Too many wrong codes were tried. You can try again in $_temp0.';
  }

  @override
  String roomAttemptsSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count seconds',
      one: '1 second',
    );
    return 'Too many wrong codes were tried. You can try again in $_temp0.';
  }

  @override
  String get roomAttemptsOver => 'You can try again now.';

  @override
  String get roomOtherTitle => 'You are already in a room';

  @override
  String roomOtherBody(String code) {
    return 'You are in room $code. Joining this one takes you out of it.';
  }

  @override
  String roomOtherBodyGame(String code) {
    return 'Your game in room $code is still running. Joining this one ends it for you.';
  }

  @override
  String roomOtherCreateBody(String code) {
    return 'You are in room $code. Creating a new one takes you out of it.';
  }

  @override
  String get roomOtherSwitch => 'Join this room';

  @override
  String get roomOtherBack => 'Back to my room';

  @override
  String get roomRunningTitle => 'A game is running';

  @override
  String get roomRunningBody =>
      'We will let you in when it ends. Keep this page open.';

  @override
  String get roomFilledTitle => 'The room filled up';

  @override
  String get roomFilledBody => 'The game ended, but there is no seat left.';

  @override
  String get roomKickedTitle => 'You were removed';

  @override
  String get roomKickedBody =>
      'The host removed you. You cannot join this room again.';

  @override
  String get roomClosedTitle => 'The room has closed';

  @override
  String get roomClosedBody => 'This room\'s time is up.';

  @override
  String get roomLeftTitle => 'You left the room';

  @override
  String get roomLeftBody => 'You left this room in another tab.';

  @override
  String get roomAccountTitle => 'Your account changed';

  @override
  String get roomAccountBody => 'You joined this room with your other account.';

  @override
  String get roomAccountEnter => 'Join with this account';

  @override
  String get roomSignedOutTitle => 'You are signed out';

  @override
  String get roomSignedOutBody => 'Join the room again to go on.';

  @override
  String get roomEnterAgain => 'Join again';

  @override
  String get roomFailedTitle => 'Could not enter the room';

  @override
  String get roomRetry => 'Try again';

  @override
  String get roomOtherRoom => 'Another room';

  @override
  String get roomCreateNew => 'Create a new room';

  @override
  String get roomBackIn => 'Back to the room';

  @override
  String get roomGetReady => 'Get ready!';

  @override
  String get roomFirstPhoto => 'The first photo is coming';

  @override
  String roomCountPhotos(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'photos',
      one: 'photo',
    );
    return '$_temp0';
  }

  @override
  String get roomCountSeconds => 'seconds per round';

  @override
  String roomCountMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'minutes per round',
      one: 'minute per round',
    );
    return '$_temp0';
  }

  @override
  String roomCountPlayers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'players',
      one: 'player',
    );
    return '$_temp0';
  }

  @override
  String roomGuessedCount(int done, int all) {
    return '$done / $all';
  }

  @override
  String get roomGuessedWord => 'guessed';

  @override
  String roomGuessedSemantic(int done, int all) {
    return '$done of $all players guessed';
  }

  @override
  String roomFaceSemantic(String name, String status) {
    return '$name: $status';
  }

  @override
  String get roomClock => 'Time';

  @override
  String get roomSentTitle => 'Your guess is in';

  @override
  String get roomTimeUpBody => 'You sent no guess this round';

  @override
  String roomLeftToGuess(String count) {
    String _temp0 = intl.Intl.selectLogic(count, {
      '1': 'One player left',
      '2': 'Two players left',
      '3': 'Three players left',
      '4': 'Four players left',
      '5': 'Five players left',
      '6': 'Six players left',
      '7': 'Seven players left',
      '8': 'Eight players left',
      '9': 'Nine players left',
      'other': '$count players left',
    });
    return '$_temp0';
  }

  @override
  String get roomAnswerAfter => 'Then the answer';

  @override
  String get roomThinking => 'thinking';

  @override
  String get roomNoConnection => 'no connection';

  @override
  String get roomResultComing => 'The result is coming';

  @override
  String get roomNext => 'Next';

  @override
  String get roomNextFinish => 'Finish';

  @override
  String roomNextSemantic(String label, int seconds) {
    return '$label: $seconds seconds';
  }

  @override
  String roomClosestOne(String name, String km) {
    return 'Closest: $name, $km km';
  }

  @override
  String roomClosestTwo(String first, String second, String km) {
    return 'Closest: $first and $second, $km km';
  }

  @override
  String roomClosestMany(int count, String km) {
    return 'Closest: $count players, $km km';
  }

  @override
  String get roomNobodyGuessed => 'Nobody guessed this round';

  @override
  String roomRoundPoints(String points) {
    return 'You got $points points this round';
  }

  @override
  String get roomRoundNoPoints => 'No points for you this round';

  @override
  String roomPlaceNumber(int rank) {
    return '$rank.';
  }

  @override
  String roomPlaceSemantic(int rank) {
    return 'Your place: $rank';
  }

  @override
  String get roomRanking => 'Ranking';

  @override
  String get roomTotal => 'Total';

  @override
  String get roomThisRoundSmall => 'this round';

  @override
  String get roomGone => 'Left';

  @override
  String get roomNoAnswer => 'The answer cannot be shown';

  @override
  String get roomSkip => 'Go on now';

  @override
  String roomMovedUp(int count) {
    return 'up $count';
  }

  @override
  String roomMovedDown(int count) {
    return 'down $count';
  }

  @override
  String get roomMovedNone => 'same place';

  @override
  String roomRowSemantic(int rank, String name, String gained, String total) {
    return '$rank. $name, $gained points this round, $total points in total';
  }

  @override
  String roomFinalSemantic(int rank, String name, String total) {
    return '$rank. $name, $total points';
  }

  @override
  String get roomResultMapSemantic =>
      'Result map: the right place and everybody\'s guess';

  @override
  String roomWinner(String name) {
    return '$name wins!';
  }

  @override
  String roomWinnersTwo(String first, String second) {
    return '$first and $second win!';
  }

  @override
  String get roomTie => 'It\'s a tie!';

  @override
  String get roomRounds => 'Round by round';

  @override
  String get roomShareResult => 'Share the result';

  @override
  String get roomShareHeading => 'PastPin · With friends';

  @override
  String get roomStories => 'The stories of the photos';

  @override
  String get roomNoStory => 'This photo has no story';

  @override
  String get roomPlayAgain => 'Play again';

  @override
  String roomPlayAgainWait(String name) {
    return 'You return to the lobby when $name starts again';
  }

  @override
  String get roomOwnerAway => 'Waiting for the room owner';

  @override
  String get roomTitleTimeTraveler => 'Time Traveller';

  @override
  String get roomTitleTimeTravelerWhy => 'Most points for the year';

  @override
  String get roomTitleCompass => 'Compass';

  @override
  String get roomTitleCompassWhy => 'Most points for the place';

  @override
  String get roomTitleSharpshooter => 'Sharpshooter';

  @override
  String get roomTitleSharpshooterWhy => 'The closest guess of all';

  @override
  String get roomTitleLightning => 'Lightning';

  @override
  String get roomTitleLightningWhy => 'The fastest guesses';

  @override
  String get roomTitleComeback => 'Comeback';

  @override
  String get roomTitleComebackWhy => 'Climbed the most places';

  @override
  String get roomTitleSteady => 'Steady';

  @override
  String get roomTitleSteadyWhy => 'The most even rounds';

  @override
  String get roomLeaveGameTitle => 'Do you want to leave the game?';

  @override
  String get roomLeaveGameBody =>
      'You cannot come back until the game ends. Your points stay in the ranking.';
}
