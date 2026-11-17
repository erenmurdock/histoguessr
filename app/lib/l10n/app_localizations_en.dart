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
}
