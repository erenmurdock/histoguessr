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
  String get whereExpand => 'Haritayı büyüt';

  @override
  String get whereLarger => 'Daha büyük';

  @override
  String get whereSmaller => 'Daha küçük';

  @override
  String get whereClose => 'Haritayı kapat';

  @override
  String get whereExpandedPlaceholder => 'Harita büyütüldü';

  @override
  String get whereExpandedPanelSemantic => 'Büyütülmüş tahmin haritası';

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

  @override
  String get errorNotAuthenticated =>
      'Oturum açılamadı. Sayfayı yenileyip tekrar deneyin.';

  @override
  String get errorGameNotFound => 'Oyun bulunamadı.';

  @override
  String get errorRoundNotFound => 'Tur bulunamadı.';

  @override
  String get errorInvalidEra => 'Seçilen dönem geçersiz.';

  @override
  String get errorInvalidRegion => 'Seçilen bölge geçersiz.';

  @override
  String get errorInvalidKind => 'Seçilen görsel türü geçersiz.';

  @override
  String get errorInvalidTimeLimit => 'Seçilen süre geçersiz.';

  @override
  String get errorInvalidYear => 'Yıl geçersiz.';

  @override
  String get errorInvalidLatitude => 'Konum geçersiz (enlem).';

  @override
  String get errorInvalidLongitude => 'Konum geçersiz (boylam).';

  @override
  String get errorGuessIncomplete => 'Tahmin için hem yıl hem konum gerekli.';

  @override
  String get errorGameFinished => 'Bu oyun bitti.';

  @override
  String get errorRoundAlreadyGuessed =>
      'Bu tur için zaten tahmin gönderdiniz.';

  @override
  String get errorRoundClosed => 'Bu tur kapandı.';

  @override
  String get errorNoMoreHints => 'Açılacak başka ipucu yok.';

  @override
  String get errorHintsDisabled => 'Günlük Meydan Okuma\'da ipucu yok.';

  @override
  String get errorNotEnoughImages =>
      'Bu filtreyle yeterli görsel yok. Filtreleri genişletin.';

  @override
  String get errorRoundUnavailable => 'Bu tur şu an kullanılamıyor.';

  @override
  String get errorModeNotSupported => 'Bu oyun modu desteklenmiyor.';

  @override
  String get errorNetworkError =>
      'Bağlantı kurulamadı. İnternetinizi kontrol edip tekrar deneyin.';

  @override
  String get errorParseError => 'Sunucudan beklenmeyen bir yanıt geldi.';

  @override
  String get errorUnknownGameError => 'Beklenmeyen bir hata oluştu.';

  @override
  String get guessSubtitleFree => 'Serbest oyun';

  @override
  String guessSubtitleDaily(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat(
      'd MMMM',
      localeName,
    );
    final String dateString = dateDateFormat.format(date);

    return 'Günlük meydan okuma · $dateString';
  }

  @override
  String get guessRoundLabel => 'Tur';

  @override
  String guessRoundValue(int current, int total) {
    return '$current / $total';
  }

  @override
  String get guessRoundProgressSemantic => 'Tur ilerlemesi';

  @override
  String get guessScoreLabel => 'Puan';

  @override
  String guessTimeSemantic(int minutes, int seconds) {
    return 'Kalan süre $minutes dakika $seconds saniye';
  }

  @override
  String get guessPhotoTip =>
      'Kıyafetlere, mimariye, araçlara ve fotoğrafın dokusuna dikkat et. Konum ve tarih tur sonunda açıklanır.';

  @override
  String get guessPhotoSemantic => 'Tahmin edilecek tarihi görsel';

  @override
  String get guessImageLoading => 'Görsel yükleniyor';

  @override
  String get guessImageError => 'Görsel yüklenemedi.';

  @override
  String get guessKindReal => 'Gerçek arşiv fotoğrafı';

  @override
  String get guessKindAi => 'Yapay zekâ canlandırması';

  @override
  String get guessZoomIn => 'Fotoğrafı yakınlaştır';

  @override
  String get guessZoomOut => 'Fotoğrafı uzaklaştır';

  @override
  String get guessFullscreen => 'Tam ekran';

  @override
  String get guessCloseFullscreen => 'Tam ekranı kapat';

  @override
  String get guessHintButton => 'İpucu';

  @override
  String get guessHintCost => '−500';

  @override
  String get guessHintsTitle => 'Açılan ipuçları';

  @override
  String guessHintSemantic(int number, String title, String body) {
    return 'İpucu $number: $title. $body';
  }

  @override
  String get guessSubmit => 'Tahmini gönder';

  @override
  String get guessSubmitting => 'Gönderiliyor…';

  @override
  String get guessSelectionLabel => 'Seçimin:';

  @override
  String get guessSelectionNoPin => 'iğne bırakılmadı';

  @override
  String get guessResultTimedOut => 'Süre doldu';

  @override
  String get guessResultTimedOutBody =>
      'Bu tur için tahmin kaydedilmedi; 0 puan.';

  @override
  String get guessNextRound => 'Sonraki tur';

  @override
  String get guessFinishedTitle => 'Oyun bitti';

  @override
  String guessFinishedBody(String score) {
    return 'Toplam puan: $score';
  }

  @override
  String get guessLoading => 'Tur yükleniyor';

  @override
  String get guessRetry => 'Tekrar dene';

  @override
  String get guessConfigErrorTitle => 'Uygulama yapılandırması eksik';

  @override
  String get guessCorrectAnswer => 'DOĞRU CEVAP';

  @override
  String guessRoundCompleted(int current, int total) {
    return 'Tur $current / $total tamamlandı';
  }

  @override
  String guessScoreGain(String points) {
    return '+$points';
  }

  @override
  String guessScoreGainSemantic(String points) {
    return 'Bu turdan kazanılan $points puan';
  }

  @override
  String get guessResultThisRound => 'Bu tur';

  @override
  String get guessResultOutOf => '/ 10.000 puan';

  @override
  String guessResultHintPenaltyLine(String penalty) {
    return 'İpucu cezası −$penalty';
  }

  @override
  String get guessResultTimeTitle => 'Zaman';

  @override
  String get guessResultPlaceTitle => 'Konum';

  @override
  String guessResultPartOf(String score) {
    return '$score / 5.000';
  }

  @override
  String get guessResultTimeBarSemantic => 'Zaman puanı';

  @override
  String get guessResultPlaceBarSemantic => 'Konum puanı';

  @override
  String get guessTimelineGuess => 'Tahmin';

  @override
  String get guessTimelineActual => 'Gerçek';

  @override
  String guessYearsOff(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count yıl fark.',
      one: '1 yıl fark.',
    );
    return '$_temp0';
  }

  @override
  String get guessExactHit => 'Tam isabet!';

  @override
  String get guessInRange => 'Doğru aralıktasın.';

  @override
  String get guessRecentTolerance =>
      'Yakın dönemlerde tolerans daha dar tutulur.';

  @override
  String get guessMapGuessCaption => 'Tahminin';

  @override
  String get guessMapActualCaption => 'Gerçek';

  @override
  String guessMapCaptionWithPlace(String label, String place) {
    return '$label · $place';
  }

  @override
  String guessDistanceAway(String km) {
    return 'Tahminin doğru konumdan yaklaşık $km km uzakta.';
  }

  @override
  String guessDistancePill(String km) {
    return '≈ $km km';
  }

  @override
  String get guessNoGuess => 'Tahmin yapılmadı.';

  @override
  String get guessSeeResults => 'Sonuçları gör';

  @override
  String get guessResultHintsTitle => 'Bu karedeki ipuçları';

  @override
  String guessSourceCredit(String credit) {
    return 'Kaynak: $credit';
  }

  @override
  String guessResultSemanticFull(
    String score,
    String time,
    String location,
    String km,
    String years,
  ) {
    return 'Bu tur $score puan; zaman $time, konum $location; tahminin $km km uzakta. $years';
  }

  @override
  String guessResultSemanticNoGuess(
    String score,
    String time,
    String location,
  ) {
    return 'Bu tur $score puan; zaman $time, konum $location; tahmin yapılmadı.';
  }

  @override
  String get guessResultMapSemantic => 'Sonuç haritası: tahmin ve doğru konum';
}
