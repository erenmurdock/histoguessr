// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Turkish (`tr`).
class AppLocalizationsTr extends AppLocalizations {
  AppLocalizationsTr([String locale = 'tr']) : super(locale);

  @override
  String get yearSliderTitle => 'Ne zaman?';

  @override
  String get yearSliderMaxPoints => '5.000 puan';

  @override
  String get yearSliderHint => 'Yıl kaydırıcısı (yakın dönemler daha geniş)';

  @override
  String get yearSliderSemanticLabel => 'Tahmin edilen yıl';

  @override
  String get yearSliderBack10 => '10 yıl geri';

  @override
  String get yearSliderBack1 => '1 yıl geri';

  @override
  String get yearSliderForward1 => '1 yıl ileri';

  @override
  String get yearSliderForward10 => '10 yıl ileri';

  @override
  String get eraBc => 'MÖ';

  @override
  String get eraAd => 'MS';
}
