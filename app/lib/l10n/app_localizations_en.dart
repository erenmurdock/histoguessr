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
}
