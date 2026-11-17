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

  @override
  String get whereTitle => 'Nerede?';

  @override
  String get whereMaxPoints => '5.000 puan';

  @override
  String get whereHint =>
      'Haritaya tıkla, iğneni bırak. Yakınlaştırıp ince ayar yapabilirsin.';

  @override
  String get whereMapSemanticLabel => 'Tahmin haritası';

  @override
  String get whereMapSemanticHint => 'İğneyi harita merkezine bırak';

  @override
  String get whereZoomIn => 'Yakınlaştır';

  @override
  String get whereZoomOut => 'Uzaklaştır';

  @override
  String get whereNoPin => 'Henüz iğne bırakılmadı';

  @override
  String whereNearPlace(String name) {
    return '$name civarı';
  }

  @override
  String whereNearestPlace(String name) {
    return 'En yakın: $name';
  }

  @override
  String get coordNorth => 'K';

  @override
  String get coordSouth => 'G';

  @override
  String get coordEast => 'D';

  @override
  String get coordWest => 'B';
}
