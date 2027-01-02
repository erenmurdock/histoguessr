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
  String get whereMapLoading => 'Harita yükleniyor';

  @override
  String get whereMapFailed => 'Harita yüklenemedi';

  @override
  String get whereMapRetry => 'Tekrar dene';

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
  String get errorGameNotFinished => 'Bu oyun henüz bitmedi.';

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
  String get guessSubmit => 'Tahmin et';

  @override
  String get guessSubmitting => 'Gönderiliyor…';

  @override
  String get guessResultTimedOut => 'Süre doldu';

  @override
  String get guessResultTimedOutBody =>
      'Bu tur için tahmin kaydedilmedi; 0 puan.';

  @override
  String get guessNextRound => 'Sonraki tur';

  @override
  String get guessLoading => 'Tur yükleniyor';

  @override
  String get guessRetry => 'Tekrar dene';

  @override
  String get guessConfigErrorTitle => 'Uygulama yapılandırması eksik';

  @override
  String get guessCorrectAnswer => 'Doğru cevap';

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
  String get guessPointsThisRound => 'puan bu tur';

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
  String guessYearsOffShort(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count yıl fark',
      one: '1 yıl fark',
    );
    return '$_temp0';
  }

  @override
  String get guessExactHitShort => 'Tam isabet';

  @override
  String get guessInRangeShort => 'Aralıkta';

  @override
  String get guessNoGuessShort => 'Tahmin yok';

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
  String guessDistanceAwayShort(String km) {
    return '$km km uzakta';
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

  @override
  String get gameOverTitle => 'Oyun bitti';

  @override
  String gameOverRoundN(int n) {
    return 'Tur $n';
  }

  @override
  String get gameOverKindAi => 'AI canlandırma';

  @override
  String get gameOverNoGuess => 'Tahmin yok';

  @override
  String gameOverYearsOff(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count yıl',
      one: '1 yıl',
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
    return 'Tur $round: $title, $answerYears. $guess Yıl $yearScore puan, konum $locationScore puan, toplam $total puan.';
  }

  @override
  String gameOverGuessSemantic(String year, String detail) {
    return 'Tahminin $year, $detail.';
  }

  @override
  String get gameOverLoading => 'Oyun özeti yükleniyor';

  @override
  String get gameOverModeDaily => 'Günlük meydan okuma';

  @override
  String get gameOverModeFree => 'Serbest oyun';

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
    return 'PastPin · Günlük · $date';
  }

  @override
  String get gameOverShareHeadingFree => 'PastPin · Serbest oyun';

  @override
  String gameOverCardSubtitle(String max, String mode) {
    return '/ $max · $mode';
  }

  @override
  String gameOverCardFooter(String site) {
    return '$site · Sen de dene';
  }

  @override
  String gameOverCardSemantic(String date, String score) {
    return 'Paylaşılabilir skor kartı: $date, $score puan';
  }

  @override
  String gameOverSquareSemantic(String score) {
    return '$score puan';
  }

  @override
  String get gameOverLabelYear => 'Yıl';

  @override
  String get gameOverLabelLocation => 'Konum';

  @override
  String get gameOverCopyText => 'Kopyala';

  @override
  String get gameOverDownload => 'Görseli indir';

  @override
  String get gameOverWhatsapp => 'WhatsApp';

  @override
  String get gameOverX => 'X';

  @override
  String get gameOverCopied => 'Metin kopyalandı';

  @override
  String get gameOverCopyFailed => 'Metin kopyalanamadı';

  @override
  String get gameOverDownloadFailed => 'Görsel indirilemedi';

  @override
  String get gameOverShareOpenFailed => 'Paylaşım sayfası açılamadı';

  @override
  String get gameOverShareNote =>
      'Kart cevapları göstermez; arkadaşların aynı kareleri bozulmadan oynayabilir.';

  @override
  String get playTitle => 'Oyununu kur';

  @override
  String playSubtitle(String max) {
    return '5 fotoğraf, en çok $max puan';
  }

  @override
  String get playNavPlay => 'Oyna';

  @override
  String get playNavDaily => 'Günlük';

  @override
  String get playEraTitle => 'Dönem';

  @override
  String get playEraHint => 'Birden fazla seçebilirsin';

  @override
  String get playEraAll => 'Tüm dönemler';

  @override
  String get playRegionTitle => 'Bölge';

  @override
  String get playRegionHint => 'Seçersen harita oraya yakınlaşır';

  @override
  String get playRegionWorld => 'Dünya';

  @override
  String get playKindTitle => 'Fotoğraf türü';

  @override
  String get playKindAll => 'Hepsi';

  @override
  String get playKindReal => 'Gerçek';

  @override
  String get playKindAi => 'AI canlandırma';

  @override
  String get playTimeTitle => 'Tur süresi';

  @override
  String get playTimeNone => 'Süresiz';

  @override
  String get playTime2m => '2 dk';

  @override
  String get playTime1m => '1 dk';

  @override
  String get playTime30s => '30 sn';

  @override
  String get playSummaryTitle => 'Seçimine uyan';

  @override
  String get playRowEra => 'Dönem';

  @override
  String get playRowRegion => 'Bölge';

  @override
  String get playRowKind => 'Tür';

  @override
  String get playRowTime => 'Süre';

  @override
  String playPoolCount(String count) {
    return 'Seçimine uyan $count fotoğraf var.';
  }

  @override
  String get playPoolLoading => 'Fotoğraf sayısı hesaplanıyor';

  @override
  String get playPoolNotEnough =>
      'Bu seçimle yeterli fotoğraf yok. Seçimini genişlet.';

  @override
  String get playPoolError =>
      'Fotoğraf sayısı alınamadı. Seçimini değiştirip tekrar dene.';

  @override
  String get playStart => 'Oyunu başlat';

  @override
  String get playStarting => 'Oyun hazırlanıyor';

  @override
  String get playOptionsError => 'Filtre listesi yüklenemedi.';

  @override
  String get playRetry => 'Tekrar dene';

  @override
  String get eraAncient => 'Antik';

  @override
  String get eraAncientRange => 'MÖ 3000–500';

  @override
  String get eraMedieval => 'Orta Çağ';

  @override
  String get eraMedievalRange => '500–1500';

  @override
  String get eraEarlyModern => 'Erken modern';

  @override
  String get eraEarlyModernRange => '1500–1800';

  @override
  String get eraNineteenthCentury => '19. yüzyıl';

  @override
  String get eraNineteenthCenturyRange => '1800–1900';

  @override
  String get eraEarlyTwentieth => '1900–1950';

  @override
  String get eraModern => '1950–bugün';

  @override
  String get regionTurkey => 'Türkiye';

  @override
  String get regionEurope => 'Avrupa';

  @override
  String get regionMiddleEast => 'Orta Doğu';

  @override
  String get regionAsia => 'Asya';

  @override
  String get regionAfrica => 'Afrika';

  @override
  String get regionAmericas => 'Amerika';

  @override
  String get regionOceania => 'Okyanusya';

  @override
  String dailyDateLine(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat(
      'd MMMM EEEE',
      localeName,
    );
    final String dateString = dateDateFormat.format(date);

    return '$dateString';
  }

  @override
  String get dailyTitle => 'Günlük oyun';

  @override
  String get dailySubtitle => 'Herkese aynı 5 kare. Günde tek hakkın var.';

  @override
  String get dailyTileRoundsTitle => '5 kare';

  @override
  String dailyTileRoundsBody(String max) {
    return 'en çok $max puan';
  }

  @override
  String get dailyTileTimeTitle => '2 dakika';

  @override
  String get dailyTileTimeBody => 'her kare için';

  @override
  String get dailyTileHintsTitle => 'İpucu yok';

  @override
  String get dailyTileHintsBody => 'herkes eşit';

  @override
  String get dailyStart => 'Başla';

  @override
  String get dailyContinue => 'Devam et';

  @override
  String dailyProgress(int done, int total) {
    return '$done / $total kare tamamlandı';
  }

  @override
  String dailySlotSemantic(int n) {
    return 'Kare $n';
  }

  @override
  String dailySlotDoneSemantic(int n) {
    return 'Kare $n tamamlandı';
  }

  @override
  String get dailyYourScore => 'Bugünkü puanın';

  @override
  String get dailyShare => 'Sonucu paylaş';

  @override
  String get dailyViewAnswers => 'Cevapları gör';

  @override
  String get dailyNextIn => 'Sonraki oyuna kalan süre';

  @override
  String dailyCountdownSemantic(String time) {
    return '$time kaldı';
  }

  @override
  String get dailyWhileWaiting => 'Beklerken serbest oyna';

  @override
  String get dailyRetry => 'Tekrar dene';

  @override
  String get dailyLoading => 'Günlük durum yükleniyor';

  @override
  String get dailyBackToDaily => 'Günlük sayfasına dön';

  @override
  String get loginTitle => 'Skorunu kaydet';

  @override
  String get loginSubtitle =>
      'Puanların, günlük serin ve dönem başarın profilinde birikir.';

  @override
  String get loginGoogle => 'Google ile devam et';

  @override
  String get loginOr => 'veya';

  @override
  String get loginEmailLabel => 'E-posta adresin';

  @override
  String get loginEmailHint => 'ad@ornek.com';

  @override
  String get loginEmailInvalid => 'Geçerli bir e-posta adresi yaz.';

  @override
  String get loginSend => 'Giriş kodu gönder';

  @override
  String get loginSending => 'Gönderiliyor…';

  @override
  String loginSendCooldown(int seconds) {
    return 'Tekrar gönder ($seconds sn)';
  }

  @override
  String get loginNoPassword =>
      'Şifre yok, e-postana tek kullanımlık kod gelir.';

  @override
  String get loginGuestEmailNote =>
      'Adres bir hesaba aitse misafir oyunların oraya aktarılır.';

  @override
  String get loginSentTitle => 'Kod gönderildi';

  @override
  String loginSentBody(String email) {
    return '$email adresine 6 haneli bir kod yolladık. Kodu buraya yaz. 15 dakika geçerli.';
  }

  @override
  String get loginCodeLabel => '6 haneli kod';

  @override
  String get loginCodeIncomplete => '6 haneli kodu yaz.';

  @override
  String get loginCodeSubmit => 'Giriş yap';

  @override
  String get loginCodeChecking => 'Kontrol ediliyor…';

  @override
  String get loginResend => 'Tekrar gönder';

  @override
  String get loginCodeBack => 'Geri dön';

  @override
  String get authErrorInvalidCode =>
      'Kod yanlış ya da süresi dolmuş. Kontrol et ya da yeni bir kod iste.';

  @override
  String get loginUseOther => 'Farklı bir adres kullan';

  @override
  String get loginGuest => 'Misafir olarak devam et';

  @override
  String get loginLegal =>
      'Devam ederek Kullanım Koşulları\'nı ve Gizlilik Politikası\'nı kabul etmiş olursun.';

  @override
  String get legalTerms => 'Kullanım Koşulları';

  @override
  String get legalPrivacy => 'Gizlilik Politikası';

  @override
  String get legalKvkk => 'KVKK aydınlatma metni';

  @override
  String get legalKvkkLead => 'Kişisel verilerinin işlenmesi hakkında bilgi:';

  @override
  String get legalOpensInNewTab => 'yeni sekmede açılır';

  @override
  String get loginClose => 'Kapat';

  @override
  String get loginAlreadySignedIn => 'Zaten giriş yaptın.';

  @override
  String get authCallbackWorking => 'Giriş tamamlanıyor…';

  @override
  String get authConflictTitle => 'Bu Google hesabı zaten kayıtlı';

  @override
  String get authConflictBody =>
      'Bu Google hesabı başka bir PastPin hesabına bağlı. İstersen o hesapla giriş yapabilirsin.';

  @override
  String get authConflictWarning => 'Misafir oyunların bu hesaba aktarılacak.';

  @override
  String get authConflictSignIn => 'Bu hesapla giriş yap';

  @override
  String get authConflictCancel => 'Vazgeç';

  @override
  String get authFailedTitle => 'Giriş tamamlanamadı';

  @override
  String get authBackToLogin => 'Giriş sayfasına dön';

  @override
  String get authErrorRateLimited =>
      'Çok fazla deneme yapıldı. Biraz bekleyip tekrar dene.';

  @override
  String get authErrorInvalidEmail => 'Geçerli bir e-posta adresi yaz.';

  @override
  String get authErrorIdentityConflict =>
      'Bu hesap başka bir kullanıcıya bağlı.';

  @override
  String get authErrorExpiredLink =>
      'Bu girişin süresi dolmuş ya da daha önce tamamlanmış. Yeniden giriş yap.';

  @override
  String get authErrorWrongBrowser =>
      'Giriş bu tarayıcıda tamamlanamadı. Girişi başlattığın tarayıcıda yeniden dene.';

  @override
  String get authErrorCancelled => 'Giriş iptal edildi.';

  @override
  String get authErrorProviderUnavailable =>
      'Bu giriş yöntemi şu an kullanılamıyor.';

  @override
  String get authErrorNetwork =>
      'Bağlantı kurulamadı. İnternetini kontrol edip tekrar dene.';

  @override
  String get authErrorUnknown => 'Giriş yapılamadı. Biraz sonra tekrar dene.';

  @override
  String get authSignIn => 'Giriş yap';

  @override
  String get authMenuLabel => 'Hesap menüsü';

  @override
  String get authSignOut => 'Çıkış yap';

  @override
  String get sessionErrorMessage =>
      'Bağlantı kurulamadı. Biraz sonra tekrar dene.';

  @override
  String get sessionRetry => 'Tekrar dene';

  @override
  String get sessionLoading => 'Bağlanılıyor';

  @override
  String get captchaFailedMessage =>
      'Güvenlik doğrulaması tamamlanamadı. Sayfayı yenileyip tekrar dene.';

  @override
  String get captchaScriptBlocked =>
      'Doğrulama kutusu yüklenemedi. Reklam/izleyici engelleyicini kapatıp sayfayı yenile.';

  @override
  String get captchaChallengeTitle => 'Güvenlik doğrulaması';

  @override
  String get captchaChallengeSemantic =>
      'Güvenlik doğrulaması gerekiyor. Ekranın altındaki kutuyu işaretle.';

  @override
  String get errorNotAnonymous =>
      'Bu işlem yalnızca misafir oturumu için geçerli.';

  @override
  String get errorNotPermanent =>
      'Oyunları aktarmak için bir hesapla giriş yapmalısın.';

  @override
  String get errorTooManyTickets =>
      'Çok fazla aktarım isteği. Biraz sonra tekrar dene.';

  @override
  String get errorTicketInvalid => 'Misafir oyunları aktarılamadı.';

  @override
  String mergeMoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Misafir oyunlarından $count tanesi hesabına aktarıldı.',
      one: 'Misafir oyunlarından 1 tanesi hesabına aktarıldı.',
    );
    return '$_temp0';
  }

  @override
  String get mergeSkippedDaily => 'Aynı güne ait günlük oyun aktarılmadı.';

  @override
  String get mergeFailed => 'Misafir oyunları aktarılamadı.';

  @override
  String get errorConfirmMismatch => 'Onay kelimesi doğru değil.';

  @override
  String get errorReauthRequired =>
      'Güvenlik için tekrar giriş yapman gerekiyor.';

  @override
  String get errorAdminAccount =>
      'Yönetici hesapları buradan silinemez. Önce yönetici yetkisinin kaldırılması gerekir.';

  @override
  String get errorInvalidDisplayName =>
      'Görünen ad 2–30 karakter olmalı ve kontrol karakteri içermemeli.';

  @override
  String get loginReauthTitle => 'Güvenlik için tekrar giriş yap';

  @override
  String get loginReauthBody =>
      'Bu işlem için kimliğini yeniden doğrulaman gerekiyor. Giriş yaptıktan sonra profiline dönersin ve işlemi sen tekrar başlatırsın.';

  @override
  String get authProfile => 'Profil';

  @override
  String get accountDeleted => 'Hesabın silindi.';

  @override
  String profileMemberSince(String date) {
    return '$date\'dan beri oynuyor';
  }

  @override
  String get profileAvatarSemantic => 'Profil resmi';

  @override
  String get profileNoName => 'Oyuncu';

  @override
  String get profileSettings => 'Ayarlar';

  @override
  String get profileSave => 'Kaydet';

  @override
  String get profileSaving => 'Kaydediliyor…';

  @override
  String get profileSaved => 'Kaydedildi.';

  @override
  String get identitySetupTitle => 'Takma adını ve avatarını seç';

  @override
  String get identitySetupBody =>
      'Diğer oyuncular seni bu adla ve avatarla görecek. Hazır gelen seçimle devam edebilir ya da değiştirebilirsin; profilinden her zaman güncelleyebilirsin.';

  @override
  String get identitySetupContinue => 'Devam';

  @override
  String get identitySaving => 'Kaydediliyor…';

  @override
  String get identitySectionTitle => 'Takma ad ve avatar';

  @override
  String get identityAvatarLabel => 'Avatar';

  @override
  String identityAvatarItem(int number, int total) {
    return 'Avatar $number / $total';
  }

  @override
  String identityAvatarPreview(int number) {
    return 'Seçili avatar $number';
  }

  @override
  String get identityNicknameLabel => 'Takma ad';

  @override
  String get identityNicknameHint => 'Örn. Kâşif Ada';

  @override
  String get identityNicknameRules =>
      '3–20 karakter; harf, rakam, boşluk, _ . - kullanılabilir.';

  @override
  String get identityChecking => 'Kontrol ediliyor…';

  @override
  String get identityAvailable => 'Bu ad kullanılabilir.';

  @override
  String get identityNameTooShort => 'En az 3 karakter olmalı.';

  @override
  String get identityNameTooLong => 'En çok 20 karakter olabilir.';

  @override
  String get identityNameBadCharacter =>
      'Yalnız harf, rakam, boşluk ve _ . - kullanılabilir.';

  @override
  String get identityNameNoLetter => 'En az bir harf içermeli.';

  @override
  String identityChangesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Takma adını 30 gün içinde $count kez daha değiştirebilirsin.',
      one: 'Takma adını 30 gün içinde 1 kez daha değiştirebilirsin.',
      zero: 'Bu ay takma ad değiştirme hakkın kalmadı.',
    );
    return '$_temp0';
  }

  @override
  String identityNextChange(String date) {
    return 'Takma adını $date tarihinden sonra yeniden değiştirebilirsin. Avatarını istediğin zaman değiştirebilirsin.';
  }

  @override
  String get identityPublicNote =>
      'Takma adın ve avatarın diğer oyunculara görünebilir; e-posta adresin görünmez.';

  @override
  String get errorNicknameInvalid =>
      'Takma ad 3–20 karakter olmalı; harf, rakam, boşluk ve _ . - kullanılabilir.';

  @override
  String get errorNicknameReserved => 'Bu ad kullanılamaz. Başka bir ad dene.';

  @override
  String get errorNicknameTaken =>
      'Bu ad başka bir oyuncuda. Başka bir ad dene.';

  @override
  String get errorNicknameRateLimited =>
      'Takma adını 30 günde en çok 3 kez değiştirebilirsin.';

  @override
  String get errorNicknameCheckLimited =>
      'Çok sık kontrol ettin. Biraz bekleyip tekrar dene.';

  @override
  String get errorAvatarInvalid => 'Bu avatar seçilemiyor.';

  @override
  String get errorRoomNotFound =>
      'Oda bulunamadı ya da artık bu odada değilsin.';

  @override
  String get errorPlayerNotFound => 'Bu oyuncu artık odada değil.';

  @override
  String get errorNotRoomOwner => 'Bunu yalnız oda sahibi yapabilir.';

  @override
  String get errorRoomNotInLobby => 'Oyun başladı; bunu lobide yapabilirsin.';

  @override
  String get errorRoomIsClosed => 'Bu oda kapandı.';

  @override
  String get errorNotGuest =>
      'Hesabın var: adını ve avatarını profilinden değiştirebilirsin.';

  @override
  String get errorCannotKickSelf =>
      'Kendini odadan çıkaramazsın; odadan ayrılabilirsin.';

  @override
  String get errorRoomCreateLimited =>
      'Kısa sürede çok fazla oda açtın. Biraz bekleyip tekrar dene.';

  @override
  String get errorRoomUnavailable => 'Şu an oda açılamadı. Tekrar dene.';

  @override
  String get errorNotEnoughPlayers =>
      'Oyunu başlatmak için en az 2 bağlı oyuncu gerekir.';

  @override
  String get errorRoomExpiring =>
      'Bu odanın süresi dolmak üzere. Yeni bir oda aç.';

  @override
  String get errorTooEarly => 'Sonucu birkaç saniye sonra geçebilirsin.';

  @override
  String get errorInvalidReady => 'Hazır bilgisi geçersiz.';

  @override
  String get profileLanguage => 'Dil';

  @override
  String get profileLanguageTr => 'Türkçe';

  @override
  String get profileLanguageEn => 'English';

  @override
  String get profileExport => 'Verilerimi indir';

  @override
  String get profileExporting => 'Hazırlanıyor…';

  @override
  String get profileExported => 'Verilerin indirildi.';

  @override
  String get profileExportFailed => 'Dosya indirilemedi. Tekrar dene.';

  @override
  String get profileDelete => 'Hesabımı sil';

  @override
  String get profileRetry => 'Tekrar dene';

  @override
  String get profileStatGames => 'Oynanan oyun';

  @override
  String get profileStatAverage => 'Ortalama puan';

  @override
  String get profileStatBest => 'En iyi oyun';

  @override
  String get profileStatStreak => 'Günlük seri';

  @override
  String profileStatStreakValue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count gün',
      one: '1 gün',
    );
    return '$_temp0';
  }

  @override
  String get profileStatNone => '–';

  @override
  String get profileEraTitle => 'Dönemlere göre başarın';

  @override
  String get profileEraSubtitle => 'Kare başına ortalama, en çok 10.000';

  @override
  String get profileEraNoData => '–';

  @override
  String get profileEraGeneric =>
      'Farklı dönemlerden oyunlar oynadıkça güçlü ve zayıf yönlerin burada görünür.';

  @override
  String get profileRecentTitle => 'Son oyunlar';

  @override
  String get profileRecentDaily => 'Günlük oyun';

  @override
  String profileRecentFree(String filters) {
    return 'Serbest · $filters';
  }

  @override
  String profileRecentFilters(String eras, String region) {
    return '$eras, $region';
  }

  @override
  String get profileRecentOpen => 'Oyunun sonucunu aç';

  @override
  String get profileEmptyTitle => 'Henüz tamamlanmış oyunun yok';

  @override
  String get profileEmptyBody =>
      'İlk oyununu bitirdiğinde istatistiklerin, günlük serin ve dönemlere göre başarın burada görünür.';

  @override
  String get profileEmptyPlay => 'Oyna';

  @override
  String get profileDeleteTitle => 'Hesabını silmek üzeresin';

  @override
  String get profileDeleteBody =>
      'Bu işlem geri alınamaz. Şunlar kalıcı olarak silinir:';

  @override
  String get profileDeleteItemProfile => 'Profilin ve görünen adın';

  @override
  String get profileDeleteItemGames => 'Tüm oyunların, turların ve tahminlerin';

  @override
  String get profileDeleteItemSessions => 'Tüm cihazlardaki oturumların';

  @override
  String profileDeletePrompt(String word) {
    return 'Onaylamak için aşağıya $word yaz.';
  }

  @override
  String get profileDeleteWord => 'SİL';

  @override
  String get profileDeleteField => 'Onay kelimesi';

  @override
  String get profileDeleteConfirm => 'Hesabı sil';

  @override
  String get profileDeleteCancel => 'Vazgeç';

  @override
  String get profileDeleting => 'Siliniyor…';

  @override
  String get profileReauthPrompt => 'Güvenlik için tekrar giriş yap';

  @override
  String get errorAdminRequired => 'Bu işlem için yönetici olmalısın.';

  @override
  String get errorMfaRequired =>
      'Yönetici paneli için iki adımlı doğrulama gerekiyor.';

  @override
  String get errorInvalidLimit => 'Sayfa boyutu geçersiz.';

  @override
  String get errorInvalidOffset => 'Sayfa konumu geçersiz.';

  @override
  String get errorInvalidFilter => 'Filtre geçersiz.';

  @override
  String get errorInvalidQuery =>
      'Arama metni geçersiz (en fazla 100 karakter).';

  @override
  String get adminImageErrorGeneric => 'Görsel kaydedilemedi.';

  @override
  String get adminUploadErrorGeneric => 'Görsel yüklenemedi. Tekrar dene.';

  @override
  String get adminUploadErrorWebpUnsupported =>
      'Bu tarayıcı WebP üretemiyor. Görseli Chrome, Edge ya da Firefox ile yükle.';

  @override
  String get adminUploadErrorDecodeFailed =>
      'Dosya açılamadı. JPEG, PNG ya da WebP bir görsel seç.';

  @override
  String get adminUploadErrorTooSmall =>
      'Görsel çok küçük: uzun kenarı en az 1000 piksel olmalı.';

  @override
  String get adminUploadErrorInputTooLarge =>
      'Dosya çok büyük (en çok 50 MB ve 100 megapiksel).';

  @override
  String get adminUploadErrorUnsupported =>
      'Görsel yükleme yalnızca tarayıcıda çalışır.';

  @override
  String get adminUploadErrorInProgress => 'Bir yükleme zaten sürüyor.';

  @override
  String get adminUploadErrorNetwork =>
      'Bağlantı kurulamadı. İnternetini kontrol edip tekrar dene.';

  @override
  String get adminUploadErrorAdminRequired =>
      'Bu işlem için yönetici olarak giriş yapmalısın.';

  @override
  String get adminUploadErrorMfaRequired =>
      'Önce iki adımlı doğrulama kodunu gir.';

  @override
  String get adminUploadErrorTooManyUploads =>
      'Çok fazla açık yükleme var. Biraz bekle ya da tamamlanmamış yüklemeleri temizle.';

  @override
  String get adminUploadErrorInvalidFile =>
      'Hazırlanan dosya doğrulamadan geçmedi. Başka bir görselle dene.';

  @override
  String get adminUploadErrorDuplicate => 'Bu görsel zaten havuzda var.';

  @override
  String get adminUploadErrorExpired =>
      'Yükleme kaydı geçersiz ya da süresi dolmuş. Yeniden yükle.';

  @override
  String get adminUploadErrorStorage =>
      'Dosya depoya yazılamadı. Biraz sonra tekrar dene.';

  @override
  String get adminUploadErrorGateway =>
      'Oturum doğrulanamadı (401). Yeniden giriş yap; sürerse kurulum belgesindeki verify_jwt adımına bak.';

  @override
  String get adminUploadErrorFunctionMissing =>
      'Yükleme servisi bulunamadı (admin-upload dağıtılmamış olabilir).';

  @override
  String get adminImageErrorInvalidField => 'Formda tanınmayan bir alan var.';

  @override
  String get adminImageErrorRequiredFieldMissing =>
      'Tür, dönem, bölge, ülke ve iç başlık zorunlu.';

  @override
  String get adminImageErrorInvalidCountry =>
      'Ülke kodu iki büyük harf olmalı (ör. TR).';

  @override
  String get adminImageErrorInvalidInternalTitle =>
      'İç başlık 1–200 karakter olmalı.';

  @override
  String get adminImageErrorInvalidRadius =>
      'Kabul yarıçapı 0\'dan büyük, en fazla 5000 km olmalı.';

  @override
  String get adminImageErrorInvalidLocationLabel =>
      'Yer adı 1–200 karakter olmalı (TR ve EN).';

  @override
  String get adminImageErrorInvalidResultTitle =>
      'Başlık 1–200 karakter olmalı (TR ve EN).';

  @override
  String get adminImageErrorInvalidUrl =>
      'Bağlantı http:// ya da https:// ile başlamalı, boşluk içermemeli.';

  @override
  String get adminImageErrorInvalidAuthor => 'Yazar 1–300 karakter olmalı.';

  @override
  String get adminImageErrorInvalidLicense =>
      'Lisans izinli değil (Public Domain, CC0, CC BY x.y, CC BY-SA x.y; NC/ND olmaz).';

  @override
  String get adminImageErrorInvalidSourceName =>
      'Kaynak adı 1–200 karakter olmalı.';

  @override
  String get adminImageErrorInvalidAiModel =>
      'AI modeli 1–100 karakter olmalı.';

  @override
  String get adminImageErrorInvalidAiPrompt =>
      'AI promptu 1–4000 karakter olmalı.';

  @override
  String get adminImageErrorInvalidAiDate =>
      'Üretim tarihi YYYY-AA-GG biçiminde, geçerli ve ileri tarihli olmayan bir gün olmalı.';

  @override
  String get adminImageErrorInvalidStory =>
      'Hikâye 1–2000 karakter olmalı; İngilizce hikâye için Türkçesi de gerekir.';

  @override
  String get adminImageErrorInvalidTags =>
      'Etiketler küçük harf, rakam ve _ (2–32 karakter), en fazla 10 ve tekrarsız olmalı.';

  @override
  String get adminImageErrorInvalidHints =>
      'En fazla 3 ipucu; başlık 1–80, metin 1–500 karakter (TR ve EN).';

  @override
  String get adminImageErrorInvalidAiChecks =>
      'AI kontrolleri yalnız AI görsellerde işaretlenebilir.';

  @override
  String get adminImageErrorKindMismatch =>
      'Gerçek fotoğrafta AI bilgileri (model, prompt, tarih) olamaz.';

  @override
  String get adminImageErrorRegionCountryMismatch =>
      'Türkiye\'deki görselin bölgesi Türkiye olmalı.';

  @override
  String get adminImageErrorAnswerIncomplete =>
      'Cevap eksik: yıl, konum, yarıçap, yer adları, başlıklar ve türe göre kaynak ya da AI bilgileri birlikte girilmeli.';

  @override
  String get adminImageErrorInvalidStatus => 'Geçersiz durum.';

  @override
  String get adminImageErrorInvalidUpload =>
      'Yüklenen dosyanın bilgileri geçersiz.';

  @override
  String get adminImageErrorImageNotFound => 'Görsel bulunamadı.';

  @override
  String get adminImageErrorUploadInvalid =>
      'Yükleme kullanılamıyor (süresi dolmuş, zaten kullanılmış ya da tamamlanmamış). Dosyayı yeniden yükle.';

  @override
  String get adminImageErrorStaleImage =>
      'Görsel bu arada değişti. Sayfayı yenileyip yeniden dene.';

  @override
  String get adminImageErrorImageLocked =>
      'Yayındaki ya da oynanmış görselde tür, dönem, bölge, yıl, konum, yarıçap ve dosya değiştirilemez. Gerekirse arşivleyip yenisini ekle.';

  @override
  String get adminImageErrorImageInDaily =>
      'Bu görsel bugünkü ya da yaklaşan bir günlük meydan okumada; yayından alınamaz.';

  @override
  String get adminImageErrorImageArchived =>
      'Arşivdeki görsel düzenlenemez ve yayınlanamaz; önce geri al.';

  @override
  String get adminImageErrorNotPublishable =>
      'Görsel yayın koşullarını sağlamıyor; yayın kontrolündeki eksikleri tamamla.';

  @override
  String get adminImageErrorTooManyUploads =>
      'Çok fazla yükleme başlatıldı. Biraz bekleyip yeniden dene.';

  @override
  String get adminImageErrorDuplicateImage =>
      'Bu dosya zaten başka bir görselde kullanılıyor.';

  @override
  String get adminImageErrorConstraintViolation =>
      'Veritabanı kuralı kaydı reddetti (ör. görsel aynı anda günlük sete girdi). Sayfayı yenileyip yeniden dene.';

  @override
  String get adminPanelMenu => 'Yönetici paneli';

  @override
  String get adminBrandTag => 'Yönetici';

  @override
  String get adminNavLabel => 'Yönetici menüsü';

  @override
  String get adminNavImages => 'Görseller';

  @override
  String get adminNavDaily => 'Günlük takvim';

  @override
  String get adminNavReports => 'Bildirilen hatalar';

  @override
  String get adminNavStats => 'Oyun istatistikleri';

  @override
  String get adminNavScoring => 'Puanlama ayarları';

  @override
  String get adminComingSoon => 'Yakında';

  @override
  String get adminBackToGame => 'Oyuna dön';

  @override
  String get adminImagesTitle => 'Görsel havuzu';

  @override
  String get adminNewImage => 'Yeni görsel';

  @override
  String adminTotalCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Toplam $countString kayıt';
  }

  @override
  String get adminColImage => 'Görsel';

  @override
  String get adminColKind => 'Tür';

  @override
  String get adminColStatus => 'Durum';

  @override
  String get adminColYears => 'Yıl aralığı';

  @override
  String get adminStatusDraft => 'Taslak';

  @override
  String get adminStatusReview => 'Kontrolde';

  @override
  String get adminStatusPublished => 'Yayında';

  @override
  String get adminNoAnswer => 'Cevap yok';

  @override
  String get adminImagesEmpty => 'Bu filtrelerle görsel yok.';

  @override
  String get adminPagePrev => 'Önceki';

  @override
  String get adminPageNext => 'Sonraki';

  @override
  String adminPageRange(int from, int to, int total) {
    return '$from–$to / $total';
  }

  @override
  String get adminStatPublished => 'Yayında / hedef';

  @override
  String get adminStatReview => 'Kontrolde';

  @override
  String get adminStatDraft => 'Taslak';

  @override
  String get adminStatDaily => 'Günlük takvim dolu';

  @override
  String adminStatDays(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString gün';
  }

  @override
  String get adminSearchHint => 'Başlık, ID veya yer ara';

  @override
  String get adminSearchLabel => 'Görsel ara';

  @override
  String get adminFilterAllStatuses => 'Tüm durumlar';

  @override
  String get adminFilterAllKinds => 'Tüm türler';

  @override
  String get adminFilterStatusGroup => 'Duruma göre filtrele';

  @override
  String get adminFilterKindGroup => 'Türe göre filtrele';

  @override
  String get adminKindReal => 'Gerçek';

  @override
  String get adminKindAi => 'AI';

  @override
  String get adminColCountry => 'Ülke';

  @override
  String get adminColEra => 'Dönem';

  @override
  String get adminColLicense => 'Lisans';

  @override
  String get adminEdit => 'Düzenle';

  @override
  String get adminRetry => 'Tekrar dene';

  @override
  String get adminMfaPreparing => 'Hazırlanıyor…';

  @override
  String get adminMfaEnrollTitle => 'İki adımlı doğrulamayı kur';

  @override
  String get adminMfaEnrollBody =>
      'Authenticator uygulamanla QR kodu tara, uygulamadaki 6 haneli kodu aşağıya yaz. QR kodu okuyamazsan gizli anahtarı uygulamaya elle gir.';

  @override
  String get adminMfaQrSemantic => 'Authenticator uygulaması için QR kodu';

  @override
  String get adminMfaSecretLabel => 'Gizli anahtar';

  @override
  String get adminMfaCopy => 'Anahtarı kopyala';

  @override
  String get adminMfaCopied => 'Anahtar kopyalandı';

  @override
  String get adminMfaVerifyTitle => 'Doğrulama kodu';

  @override
  String get adminMfaVerifyBody =>
      'Yönetici paneli için Authenticator uygulamandaki 6 haneli kodu yaz.';

  @override
  String get adminMfaCodeLabel => '6 haneli kod';

  @override
  String get adminMfaSubmit => 'Doğrula';

  @override
  String get adminMfaChecking => 'Doğrulanıyor…';

  @override
  String get adminMfaErrorInvalid =>
      'Kod yanlış ya da süresi geçti. Uygulamadaki güncel kodu dene.';

  @override
  String get adminMfaErrorRate =>
      'Çok fazla deneme yapıldı. Biraz bekleyip tekrar dene.';

  @override
  String get adminMfaErrorExpired => 'Doğrulama süresi doldu. Tekrar dene.';

  @override
  String get adminMfaErrorNetwork =>
      'Bağlantı kurulamadı. İnternetini kontrol edip tekrar dene.';

  @override
  String get adminMfaErrorUnknown =>
      'Doğrulama tamamlanamadı. Biraz sonra tekrar dene.';

  @override
  String get adminMfaSetupFailed => 'Kurulum başlatılamadı.';

  @override
  String adminMfaLocked(int seconds) {
    return '$seconds sn sonra tekrar deneyebilirsin';
  }

  @override
  String get guessMobileTabWhen => 'Ne zaman?';

  @override
  String get guessMobileTabWhere => 'Nerede?';

  @override
  String get guessMobileTabsSemantic => 'Tahmin sekmeleri';

  @override
  String get guessMobileTabWherePlaceholder => 'İğne bırak';

  @override
  String get guessMobileMapHint =>
      'İki parmakla yakınlaştır, dokunarak iğne bırak';

  @override
  String guessMobileMapHintWithPin(String coords) {
    return 'İki parmakla yakınlaştır, dokunarak iğne bırak · $coords';
  }

  @override
  String get guessMobileHintsButton => 'İpuçları';

  @override
  String guessMobileHintsButtonCount(int count) {
    return 'İpuçları, $count ipucu açık';
  }

  @override
  String get guessHintsSheetTitle => 'İpuçları';

  @override
  String guessHintsSheetEmpty(String points) {
    return 'Henüz ipucu açmadın. Her ipucu $points puana mal olur.';
  }

  @override
  String get guessHintsSheetNone => 'Bu turda ipucu açmadın.';

  @override
  String get guessHintsSheetNext => 'Sonraki ipucunu aç';

  @override
  String guessHintsSheetNextCost(String points) {
    return '−$points puan';
  }

  @override
  String get guessHintsSheetClose => 'İpuçlarını kapat';

  @override
  String get guessMobileTimeLabel => 'Zaman';

  @override
  String get guessMobilePlaceLabel => 'Yer';

  @override
  String guessMobilePlaceLabelKm(String km) {
    return 'Yer · $km km';
  }

  @override
  String guessMobileYearsOff(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count yıl fark',
      one: '1 yıl fark',
    );
    return '$_temp0';
  }

  @override
  String get guessMobileYearExact => 'Tam isabet';

  @override
  String get guessMobileYearInRange => 'Aralıkta';

  @override
  String guessMobileKm(String km) {
    return '$km km';
  }

  @override
  String get guessMobileHintPenaltyLabel => 'İpucu';

  @override
  String get adminFormTitleNew => 'Yeni görsel';

  @override
  String get adminFormBreadcrumbLabel => 'Sayfa yolu';

  @override
  String get adminFormSaveDraft => 'Taslak olarak kaydet';

  @override
  String get adminFormSaving => 'Kaydediliyor…';

  @override
  String get adminFormToReview => 'Kontrole gönder';

  @override
  String get adminFormPublish => 'Yayınla';

  @override
  String get adminFormSavedNotice => 'Taslak kaydedildi.';

  @override
  String get adminFormSectionBasics => 'Temel bilgiler';

  @override
  String get adminFormSectionTime => 'Zaman';

  @override
  String get adminFormSectionSource => 'Kaynak ve lisans';

  @override
  String get adminFormTimeDescription =>
      'MÖ yıllar astronomik sayıyla girilir: MÖ 1 = 0, MÖ 500 = −499.';

  @override
  String get adminFormFieldTitle => 'Başlık';

  @override
  String get adminFormFieldTitleHelp => 'Oyuncu görmez';

  @override
  String get adminFormFieldKind => 'Görsel türü';

  @override
  String get adminFormKindReal => 'Gerçek fotoğraf';

  @override
  String get adminFormKindAi => 'AI canlandırma';

  @override
  String get adminFormFieldEra => 'Dönem';

  @override
  String get adminFormFieldRegion => 'Bölge';

  @override
  String get adminFormFieldCountry => 'Ülke';

  @override
  String get adminFormFieldCountryHelp => 'İki harfli ülke kodu, ör. TR';

  @override
  String get adminFormSelectHint => 'Seç…';

  @override
  String get adminFormFieldYearMin => 'En erken yıl';

  @override
  String get adminFormFieldYearMax => 'En geç yıl';

  @override
  String get adminFormFieldSourceUrl => 'Kaynak bağlantısı';

  @override
  String get adminFormFieldSourceName => 'Kaynak adı';

  @override
  String get adminFormFieldAuthor => 'Eser sahibi';

  @override
  String get adminFormFieldLicense => 'Lisans';

  @override
  String get adminFormLicenseOther => 'Diğer…';

  @override
  String get adminFormFieldLicenseOther => 'Lisans adı';

  @override
  String get adminFormPreviewLabel => 'Görsel önizlemesi';

  @override
  String get adminFormEmptyImage => 'Henüz görsel seçilmedi';

  @override
  String get adminFormPickImage => 'Görsel seç';

  @override
  String get adminFormChangeImage => 'Görseli değiştir';

  @override
  String get adminFormPreparing => 'Hazırlanıyor ve yükleniyor…';

  @override
  String get adminFormChecksTitle => 'Dosya kontrolleri';

  @override
  String get adminFormChecksEmpty => 'Görsel seçilince burada görünür.';

  @override
  String get adminFormCheckPassed => 'Geçti';

  @override
  String get adminFormCheckFailed => 'Geçmedi';

  @override
  String adminFormCheckSize(int width, int height) {
    return 'Boyut: $width × $height px';
  }

  @override
  String get adminFormCheckFormat =>
      'WebP; EXIF, konum ve renk profili temizlendi';

  @override
  String get adminFormCheckThumb => 'Küçük görsel (480 px) hazır';

  @override
  String adminFormCheckBytes(String full, String thumb) {
    return 'Dosya boyutu: tam $full, küçük $thumb';
  }

  @override
  String get adminFormCheckDraftMin => 'Taslak için uzun kenar en az 1000 px';

  @override
  String get adminFormCheckPublishMin => 'Yayın için uzun kenar en az 1600 px';

  @override
  String get adminFormCoreLocked =>
      'Değiştirmek için arşivle ve yenisini ekle.';

  @override
  String get adminFormReload => 'Yeniden yükle';

  @override
  String get adminFormUnsavedTitle => 'Kaydedilmemiş değişiklikler var';

  @override
  String get adminFormUnsavedBody =>
      'Sayfadan çıkarsan yaptığın değişiklikler kaybolur.';

  @override
  String get adminFormLeave => 'Kaydetmeden çık';

  @override
  String get adminFormStay => 'Sayfada kal';

  @override
  String get adminStatusArchived => 'Arşivde';

  @override
  String get adminFormToDraft => 'Taslağa al';

  @override
  String get adminFormArchive => 'Arşivle';

  @override
  String get adminFormRestore => 'Taslağa al (geri yükle)';

  @override
  String get adminFormPublishCheckTitle => 'Yayın kontrolü';

  @override
  String get adminFormPublishCheckStale =>
      'Kaydedilmiş hâle göre; kaydedilmemiş değişiklikler sayılmaz.';

  @override
  String get adminPublishProblemArchived => 'Görsel arşivde değil';

  @override
  String get adminPublishProblemAnswer =>
      'Cevap (yıl, konum, kaynak) kaydedilmiş';

  @override
  String get adminPublishProblemHints => 'Tam 3 ipucu kartı kaydedilmiş';

  @override
  String get adminPublishProblemStory => 'Türkçe hikâye yazılmış';

  @override
  String get adminPublishProblemResolution => 'Uzun kenar en az 1600 px';

  @override
  String get adminPublishProblemLicense =>
      'Lisans izin verilenlerden (Public Domain, CC0, CC BY, CC BY-SA)';

  @override
  String get adminPublishProblemAiChecks => 'Üç tarihsel kontrol işaretli (AI)';

  @override
  String get adminPublishProblemArchivedBad =>
      'Görsel arşivde; önce taslağa al';

  @override
  String get adminPublishProblemAnswerBad =>
      'Cevap eksik: kaydedilmiş bir cevap yok';

  @override
  String get adminPublishProblemHintsBad => 'Tam 3 ipucu kartı gerekli';

  @override
  String get adminPublishProblemStoryBad => 'Türkçe hikâye eksik';

  @override
  String get adminPublishProblemResolutionBad =>
      'Çözünürlük düşük: uzun kenar 1600 px\'ten az';

  @override
  String get adminPublishProblemLicenseBad =>
      'Lisans izin verilen listede değil';

  @override
  String get adminPublishProblemAiChecksBad =>
      'Tarihsel kontrollerin üçü de işaretlenmeli';

  @override
  String adminFormPublishBlockedNote(Object reasons) {
    return 'Yayınlamak için: $reasons';
  }

  @override
  String get adminFormPublishBlockedDirty =>
      'Yayınlamadan önce değişiklikleri taslak olarak kaydet.';

  @override
  String get adminFormPublishBlockedDaily =>
      'Bugünkü ya da gelecek bir günlükte; yayından alınamaz.';

  @override
  String get adminFormSaveFirstTitle => 'Önce kaydet';

  @override
  String get adminFormSaveFirstBody =>
      'Kaydedilmemiş değişiklikler var. \"Taslak olarak kaydet\"e bas, sonra durumu değiştir.';

  @override
  String get adminFormOk => 'Tamam';

  @override
  String get adminFormCancel => 'Vazgeç';

  @override
  String get adminFormArchiveConfirmTitle => 'Görsel arşivlensin mi?';

  @override
  String get adminFormArchiveConfirmBody =>
      'Arşivlenen görsel oyundan kalkar, düzenlenemez ve yayınlanamaz. \"Taslağa al\" ile geri alabilirsin.';

  @override
  String get adminFormArchiveConfirmBodyPublished =>
      'Bu görsel şu an yayında; arşivlenince oyundan kalkar ve oyunculara gösterilmez. Düzenlenemez; \"Taslağa al\" ile geri alabilirsin.';

  @override
  String get adminFormToDraftConfirmTitle => 'Görsel yayından alınsın mı?';

  @override
  String get adminFormToDraftConfirmBody =>
      'Bu görsel şu an yayında; taslağa alınca oyundan kalkar ve oyunculara gösterilmez. Yeniden yayınlamak için yayın şartları tekrar denetlenir.';

  @override
  String get adminFormArchivedNotice =>
      'Bu görsel arşivde: düzenlenemez ve oyunda çıkmaz. Düzenlemek için önce \"Taslağa al (geri yükle)\".';

  @override
  String get adminFormConflictNotice =>
      'Bu görsel sen düzenlerken başka yerde değişti. Kaydedilmemiş değişiklikler uygulanamaz.';

  @override
  String get adminFormReloadConfirmTitle => 'Yeniden yüklensin mi?';

  @override
  String get adminFormReloadConfirmBody =>
      'Yeniden yüklersen kaydedilmemiş değişikliklerin kaybolur.';

  @override
  String get adminFormReloadConfirm => 'Yeniden yükle ve değişiklikleri at';

  @override
  String get adminFormStatusChanged => 'Durum güncellendi.';

  @override
  String get adminFormStatusChanging => 'Güncelleniyor…';

  @override
  String adminFormCheckRatio(int percent) {
    return 'Oyunda 3:2 çerçeveye kırpılır: görselin yaklaşık %$percent kadarı görünür';
  }

  @override
  String get adminFormCheckRatioOk => 'Oran oyun çerçevesine (3:2) uygun';

  @override
  String get adminFormIssueTitleRequired => 'Başlık boş olamaz.';

  @override
  String get adminFormIssueTitleTooLong =>
      'Başlık en çok 200 karakter olabilir.';

  @override
  String get adminFormIssueEraRequired => 'Bir dönem seç.';

  @override
  String get adminFormIssueRegionRequired => 'Bir bölge seç.';

  @override
  String get adminFormIssueCountryFormat => 'İki büyük harf yaz, ör. TR.';

  @override
  String get adminFormIssueCountryRegion =>
      'TR görselleri Türkiye bölgesinde olmalı.';

  @override
  String get adminFormIssueYearNotNumber =>
      'Yıl tam sayı olmalı (MÖ için eksi işareti).';

  @override
  String get adminFormIssueYearRange => 'Yıl −9999 ile 2100 arasında olmalı.';

  @override
  String get adminFormIssueYearOrder =>
      'En erken yıl, en geç yıldan büyük olamaz.';

  @override
  String get adminFormIssueUrlFormat =>
      'http:// ya da https:// ile başlayan bir adres yaz.';

  @override
  String get adminFormIssueTooLong => 'Metin çok uzun.';

  @override
  String get adminFormSectionLocation => 'Konum';

  @override
  String get adminFormLocationDescription =>
      'Haritaya tıkla ya da enlem ve boylamı yaz';

  @override
  String get adminFormMapLabel => 'Cevap konumu haritası';

  @override
  String get adminFormFieldLat => 'Enlem';

  @override
  String get adminFormFieldLng => 'Boylam';

  @override
  String get adminFormFieldRadius => 'Kabul yarıçapı (km)';

  @override
  String adminFormRadiusTitle(String km) {
    return 'Kabul yarıçapı: $km km';
  }

  @override
  String get adminFormRadiusSlider => 'Kabul yarıçapı kaydırıcısı (1–100 km)';

  @override
  String get adminFormRadiusHelp =>
      'Bu yarıçap içindeki tahminler tam puan alır. Şehir meydanı için 1 km, belirsiz kırsal sahne için 50 km önerilir.';

  @override
  String get adminFormShownTexts => 'Oyuncuya gösterilen metinler';

  @override
  String get adminFormFieldLocationLabelTr => 'Yer adı (TR)';

  @override
  String get adminFormFieldLocationLabelEn => 'Yer adı (EN)';

  @override
  String get adminFormFieldResultTitleTr => 'Cevap başlığı (TR)';

  @override
  String get adminFormFieldResultTitleEn => 'Cevap başlığı (EN)';

  @override
  String get adminFormFieldLocationLabelHelp =>
      'Tur sonunda gerçek konumun yanında yazar, ör. Galata Köprüsü, İstanbul';

  @override
  String get adminFormFieldResultTitleHelp =>
      'Tur sonunda “Doğru cevap” başlığı olarak görünür';

  @override
  String get adminFormIssueCoordinateNotNumber => 'Sayı yaz, ör. 41.0136.';

  @override
  String get adminFormIssueLatitudeRange => 'Enlem −90 ile 90 arasında olmalı.';

  @override
  String get adminFormIssueLongitudeRange =>
      'Boylam −180 ile 180 arasında olmalı.';

  @override
  String get adminFormIssueRadiusNotNumber => 'Yarıçap bir sayı olmalı.';

  @override
  String get adminFormIssueRadiusRange =>
      'Yarıçap 0\'dan büyük, en fazla 5000 km olmalı.';

  @override
  String get adminFormIssueAnswerRequired => 'Bu alan zorunlu.';

  @override
  String adminFormAnswerMissing(String parts) {
    return 'Cevap henüz kaydedilmedi; taslak alanları kaydedilir. Eksik: $parts.';
  }

  @override
  String get adminFormFieldAiModel => 'Model';

  @override
  String get adminFormFieldAiDate => 'Üretim tarihi';

  @override
  String get adminFormFieldAiDateHelp =>
      'YYYY-AA-GG biçiminde (ör. 2026-03-14); en erken 2000-01-01.';

  @override
  String get adminFormFieldAiPrompt => 'Prompt';

  @override
  String get adminFormAiChecksLegend =>
      'Tarihsel kontrol (yayından önce zorunlu)';

  @override
  String get adminFormAiCheckClothing => 'Kıyafetler dönemine uygun';

  @override
  String get adminFormAiCheckArchitecture => 'Mimari dönemine uygun';

  @override
  String get adminFormAiCheckObjectsText =>
      'Araç, eşya ve yazılar dönemine uygun';

  @override
  String get adminFormSectionHints => 'İpucu kartları';

  @override
  String get adminFormHintsNote => 'Sonuç ekranında gösterilir';

  @override
  String adminFormHintCard(int n) {
    return 'İpucu $n';
  }

  @override
  String get adminFormHintTitleTr => 'Başlık (TR)';

  @override
  String get adminFormHintTitleEn => 'Başlık (EN)';

  @override
  String get adminFormHintBodyTr => 'Açıklama (TR)';

  @override
  String get adminFormHintBodyEn => 'Açıklama (EN)';

  @override
  String get adminFormSectionStory => 'Hikâye';

  @override
  String get adminFormStoryNote => 'Tur bittikten sonra gösterilmek üzere';

  @override
  String get adminFormFieldStoryTr => 'Hikâye (TR)';

  @override
  String get adminFormFieldStoryEn => 'Hikâye (EN)';

  @override
  String get adminFormFieldStoryUrl => 'Hikâye kaynağı bağlantısı';

  @override
  String get adminFormSectionTags => 'Etiketler';

  @override
  String get adminFormTagsNote => 'En fazla 10; küçük harf, rakam ve _';

  @override
  String get adminFormFieldTag => 'Yeni etiket';

  @override
  String get adminFormTagAdd => 'Ekle';

  @override
  String adminFormTagRemove(String tag) {
    return '$tag etiketini kaldır';
  }

  @override
  String adminFormTagsCount(int n) {
    return '$n / 10 etiket';
  }

  @override
  String get adminFormTagIssueEmpty => 'Etiket için harf ya da rakam yaz.';

  @override
  String get adminFormTagIssueLength => 'Etiket 2–32 karakter olmalı.';

  @override
  String get adminFormTagIssueDuplicate => 'Bu etiket zaten ekli.';

  @override
  String get adminFormTagIssueFull => 'En fazla 10 etiket eklenebilir.';

  @override
  String get adminFormIssueAiDateFormat =>
      'Tarih YYYY-AA-GG biçiminde ve geçerli bir gün olmalı.';

  @override
  String get adminFormIssueAiDateRange =>
      'Tarih 2000-01-01 ile yarın arasında olmalı.';

  @override
  String get adminFormIssueStoryNeedsTr =>
      'İngilizce hikâye için Türkçesi de gerekir.';

  @override
  String get adminFormIssueHintIncomplete =>
      'Başladığın her ipucu kartında dört alan da dolu olmalı (başlık ve açıklama, TR ve EN).';

  @override
  String get adminFormIssueHintGap =>
      'İpucu kartlarını sırayla doldur; boş kartın ardına kart koyma.';

  @override
  String get adminFormIssueTagsTooMany => 'En fazla 10 etiket olabilir.';

  @override
  String get adminFormIssueLicenseNotAllowed =>
      'Bu lisans kabul edilmiyor (Public Domain, CC0, CC BY, CC BY-SA).';

  @override
  String adminFormAnswerInvalid(String parts) {
    return 'Cevap kaydedilmedi: $parts geçersiz.';
  }

  @override
  String get adminBulkOpen => 'Toplu içe aktar';

  @override
  String get adminBulkTitle => 'Toplu içe aktar';

  @override
  String get adminBulkBreadcrumb => 'Toplu içe aktar';

  @override
  String get adminBulkIntro =>
      'Bir CSV dosyası ve görseller seç. Satırlar TASLAK olarak eklenir; yayın her zaman görselin kendi formundan yapılır.';

  @override
  String get adminBulkHelp =>
      'Dönem ve bölge için veritabanı kodunu ya da görünen adı (Türkçe/İngilizce) yazabilirsin. Dosya adı \"file\" sütunuyla eşleşir (büyük/küçük harf fark etmez). Etiketler \"|\" ile ayrılır. Tek seferde en çok 100 satır ve 100 görsel.';

  @override
  String get adminBulkStepCsv => '1. CSV dosyası';

  @override
  String get adminBulkPickCsv => 'CSV seç';

  @override
  String get adminBulkStepFiles => '2. Görsel dosyaları';

  @override
  String get adminBulkPickFiles => 'Görselleri seç';

  @override
  String get adminBulkTemplate => 'Boş şablon CSV indir';

  @override
  String adminBulkCsvChosen(String name) {
    return 'CSV: $name';
  }

  @override
  String adminBulkFilesChosen(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count görsel seçildi',
      one: '1 görsel seçildi',
      zero: 'Görsel seçilmedi',
    );
    return '$_temp0';
  }

  @override
  String get adminBulkMeasuring => 'Görsel boyutları okunuyor…';

  @override
  String get adminBulkPoolLoading => 'Mükerrer kontrolü için havuz taranıyor…';

  @override
  String get adminBulkPoolPartial =>
      'Havuz kısmen tarandı (ilk 5.000 kayıt); mükerrer kontrolü eksik olabilir.';

  @override
  String get adminBulkPoolFailed =>
      'Havuz taranamadı; mükerrer kontrolü yapılmıyor.';

  @override
  String get adminBulkLoadFailed =>
      'Dönem ve bölge listesi okunamadı; CSV çözümlenemedi. Tekrar dene.';

  @override
  String get adminBulkProblemNotUtf8 =>
      'CSV UTF-8 olarak okunamadı. Dosyayı UTF-8 olarak kaydet.';

  @override
  String get adminBulkProblemMalformed =>
      'CSV biçimi bozuk (kapanmayan ya da yersiz tırnak).';

  @override
  String get adminBulkProblemNoHeader => 'CSV boş: başlık satırı yok.';

  @override
  String get adminBulkProblemFileColumn =>
      'Başlık satırında \"file\" sütunu yok.';

  @override
  String get adminBulkProblemDuplicateColumn =>
      'Başlık satırında aynı sütun birden çok kez var.';

  @override
  String get adminBulkProblemTooManyRows =>
      'CSV\'de en çok 100 satır olabilir; dosyayı gruplara böl.';

  @override
  String get adminBulkProblemTooManyFiles =>
      'En çok 100 görsel seçilebilir; gruplara böl.';

  @override
  String get adminBulkProblemNoRows => 'CSV\'de veri satırı yok.';

  @override
  String adminBulkUnknownColumns(String columns) {
    return 'Bilinmeyen sütunlar yok sayıldı: $columns';
  }

  @override
  String adminBulkUnusedFiles(int count, String names) {
    return 'CSV\'de adı geçmeyen $count görsel var: $names';
  }

  @override
  String adminBulkSummary(int ready, int warnings, int errors) {
    return '$ready hazır · $warnings uyarı · $errors hata';
  }

  @override
  String get adminBulkStatusReady => 'Hazır';

  @override
  String get adminBulkStatusWarning => 'Uyarı';

  @override
  String get adminBulkStatusError => 'Hata';

  @override
  String get adminBulkStatusRunning => 'Yükleniyor';

  @override
  String get adminBulkStatusAdded => 'Eklendi';

  @override
  String get adminBulkStatusFailed => 'Başarısız';

  @override
  String get adminBulkColRow => 'Satır';

  @override
  String get adminBulkColFile => 'Dosya';

  @override
  String get adminBulkColTitle => 'İç başlık';

  @override
  String get adminBulkColStatus => 'Durum';

  @override
  String get adminBulkColDetails => 'Ayrıntı';

  @override
  String get adminBulkSelectAll => 'Hepsini seç';

  @override
  String adminBulkStart(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count satırı taslak olarak ekle',
      one: '1 satırı taslak olarak ekle',
    );
    return '$_temp0';
  }

  @override
  String get adminBulkCancel => 'İptal';

  @override
  String get adminBulkCancelling => 'Durduruluyor… (süren satır biter)';

  @override
  String get adminBulkReport => 'Rapor CSV\'si indir';

  @override
  String get adminBulkOpenImage => 'Aç';

  @override
  String get adminBulkProgressLabel => 'İçe aktarma ilerlemesi';

  @override
  String adminBulkProgress(int done, int total) {
    return '$done / $total';
  }

  @override
  String adminBulkFinished(int done, int failed) {
    return '$done eklendi, $failed başarısız.';
  }

  @override
  String get adminBulkStopLimit =>
      'Yükleme sınırı doldu (saatte en çok 1.000, aynı anda en çok 200 açık yükleme). Bir süre sonra aynı seçimle devam et. Kayıt oluşmayan yüklemelerin açık rezervasyonları 24 saat sonra boşalır.';

  @override
  String get adminBulkStopAuth =>
      'Oturum ya da yönetici doğrulaması düştü. Yeniden giriş yapıp devam et.';

  @override
  String get adminBulkOrphan =>
      'Dosya yüklendi ama kayıt oluşmadı (öksüz yükleme).';

  @override
  String get adminBulkLeaveTitle => 'İçe aktarma sürüyor';

  @override
  String get adminBulkLeaveBody => 'Şimdi çıkarsan sıradaki satırlar eklenmez.';

  @override
  String get adminBulkLeave => 'Çık';

  @override
  String get adminBulkStay => 'Kal';

  @override
  String get adminBulkSaveFailed => 'Dosya indirilemedi.';

  @override
  String get adminBulkIssueFileMissingCell => 'Dosya adı boş.';

  @override
  String get adminBulkIssueFileNotFound => 'Bu ada sahip bir görsel seçilmedi.';

  @override
  String get adminBulkIssueFileAmbiguous =>
      'Bu adla birden çok görsel seçildi.';

  @override
  String get adminBulkIssueFileDuplicate =>
      'Bu dosya CSV\'de başka bir satırda da var.';

  @override
  String get adminBulkIssueUnknownEra =>
      'Bilinmeyen dönem (kod ya da görünen ad yaz).';

  @override
  String get adminBulkIssueUnknownRegion =>
      'Bilinmeyen bölge (kod ya da görünen ad yaz).';

  @override
  String get adminBulkIssueInvalidKind => '\"kind\" real ya da ai olmalı.';

  @override
  String get adminBulkIssueInvalidBoolean =>
      'true ya da false (ya da boş) olmalı.';

  @override
  String get adminBulkIssueInvalidTag =>
      'Geçersiz etiket (2–32 karakter olmalı).';

  @override
  String adminBulkIssueTooSmall(String size) {
    return 'Çok küçük ($size): uzun kenar en az 1000 piksel olmalı.';
  }

  @override
  String get adminBulkIssueSourceTooLarge => 'Dosya 50 MB\'tan büyük.';

  @override
  String adminBulkIssueBelowPublish(String size) {
    return '$size: yayın için uzun kenar 1600 piksel olmalı.';
  }

  @override
  String adminBulkIssueRatio(String percent) {
    return 'Oyunun 3:2 çerçevesinde kırpılır, yaklaşık %$percent görünür.';
  }

  @override
  String get adminBulkIssueSizeUnknown =>
      'Boyut okunamadı; kontrol yükleme sırasında yapılır.';

  @override
  String adminBulkIssueAnswerIncomplete(String columns) {
    return 'Cevap eksik: yalnız taslak alanları eklenir. Eksik: $columns';
  }

  @override
  String adminBulkIssueIgnoredAi(String columns) {
    return 'Gerçek görselde AI alanları yok sayılır: $columns';
  }

  @override
  String adminBulkIssueIgnoredSource(String columns) {
    return 'AI görselde kaynak alanları yok sayılır: $columns';
  }

  @override
  String get adminBulkIssuePoolTitle => 'Havuzda aynı iç başlık var.';

  @override
  String get adminBulkIssuePoolUrl => 'Havuzda aynı kaynak bağlantısı var.';

  @override
  String get adminBulkIssueCsvTitle =>
      'Bu iç başlık CSV\'de başka bir satırda da var.';

  @override
  String get adminBulkIssueCsvUrl =>
      'Bu kaynak bağlantısı CSV\'de başka bir satırda da var.';

  @override
  String adminBulkColumnLine(String column, String text) {
    return '$column: $text';
  }

  @override
  String get resultStoryTitle => 'Hikâye';

  @override
  String get resultStoryReadMore => 'Devamını oku';

  @override
  String get resultStoryClose => 'Kapat';

  @override
  String get resultStorySource => 'Kaynak';

  @override
  String get tourHelpButton => 'Nasıl oynanır?';

  @override
  String tourStepOf(int current, int total) {
    return 'Adım $current/$total';
  }

  @override
  String tourStepSemantic(int current, int total, String title, String body) {
    return 'Adım $current/$total: $title. $body';
  }

  @override
  String get tourNext => 'İleri';

  @override
  String get tourBack => 'Geri';

  @override
  String get tourSkip => 'Turu atla';

  @override
  String get tourStart => 'Başla';

  @override
  String get tourStep1Title => 'Fotoğrafa iyi bak';

  @override
  String get tourStep1Body =>
      'Kıyafetler, araçlar ve binalar yıl ve yer için ipucu verir.';

  @override
  String get tourStep2Title => 'Yeri haritada işaretle';

  @override
  String get tourStep2Body =>
      'Fotoğrafın çekildiği yere haritada dokunarak ya da tıklayarak iğne bırak.';

  @override
  String get tourStep3Title => 'Yılı seç';

  @override
  String get tourStep3Body =>
      'Kaydırıcıyla ya da düğmelerle yılı ayarla. MÖ yıllar da mümkün.';

  @override
  String get tourStep4Title => 'Tahminini gönder';

  @override
  String get tourStep4Body =>
      'Yıla ve yere ne kadar yakınsan o kadar çok puan alırsın.';

  @override
  String get adminImageErrorInvalidIds => 'Silinecek görsel seçimi geçersiz.';

  @override
  String get adminImageErrorImageNotDeletable =>
      'Yalnızca hiç yayınlanmamış, arşivde olmayan taslaklar silinebilir.';

  @override
  String get adminImageErrorImageInUse =>
      'Bu görsel bir oyunda ya da günlük sette kullanılmış; silinemez.';

  @override
  String get adminDeleteSelectAll => 'Taslakların hepsini seç';

  @override
  String adminDeleteSelectRow(String title) {
    return '$title görselini seç';
  }

  @override
  String adminDeleteSelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString seçili';
  }

  @override
  String get adminDeleteSelected => 'Seçilenleri sil';

  @override
  String get adminDeleteClearSelection => 'Seçimi temizle';

  @override
  String get adminDeleteConfirmTitle => 'Taslaklar silinsin mi?';

  @override
  String adminDeleteConfirmBody(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString taslak kalıcı olarak silinecek. Geri alınamaz.';
  }

  @override
  String get adminDeleteConfirmAction => 'Kalıcı olarak sil';

  @override
  String adminDeleteDone(int deleted) {
    final intl.NumberFormat deletedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String deletedString = deletedNumberFormat.format(deleted);

    return '$deletedString taslak silindi.';
  }

  @override
  String adminDeletePartial(int deleted, int skipped) {
    final intl.NumberFormat deletedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String deletedString = deletedNumberFormat.format(deleted);
    final intl.NumberFormat skippedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String skippedString = skippedNumberFormat.format(skipped);

    return '$deletedString taslak silindi, $skippedString görsel silinemedi.';
  }

  @override
  String get adminDeleteNone => 'Hiçbir taslak silinemedi.';

  @override
  String get adminDeleteBusy => 'Siliniyor…';

  @override
  String get adminPublishSelected => 'Seçilenleri yayınla';

  @override
  String get adminPublishConfirmTitle => 'Taslaklar yayınlansın mı?';

  @override
  String adminPublishConfirmBody(int count) {
    return '$count taslak sırayla yayınlanacak ve oyunda görünmeye başlayacak. Yayın şartlarını karşılamayanlar taslak kalır.';
  }

  @override
  String get adminPublishConfirmAction => 'Yayınla';

  @override
  String get adminPublishProgressLabel => 'Yayınlama ilerlemesi';

  @override
  String adminPublishProgress(int done, int total) {
    return '$done / $total';
  }

  @override
  String get adminPublishStop => 'Durdur';

  @override
  String get adminPublishStopping => 'Durduruluyor… (süren görsel biter)';

  @override
  String adminPublishDone(int done) {
    return '$done yayınlandı.';
  }

  @override
  String adminPublishPartial(int done, int failed) {
    return '$done yayınlandı, $failed yayınlanamadı.';
  }

  @override
  String adminPublishUntried(int count) {
    return '$count görsel denenmedi, seçili kaldı.';
  }

  @override
  String get adminFormDelete => 'Kalıcı olarak sil';

  @override
  String get guessFitAll => 'Tamamını gör';

  @override
  String get guessFitFill => 'Ekranı kapla';

  @override
  String get guessHintsPanelTitle => 'İpuçları';

  @override
  String get guessHintsCollapse => 'İpuçlarını daralt';

  @override
  String get guessHintsExpand => 'İpuçlarını aç';

  @override
  String get guessMapShrink => 'Haritayı küçült';

  @override
  String get guessMapDone => 'Tamam';

  @override
  String guessRoundBoxesSemantic(int current, int total) {
    return 'Tur $current / $total';
  }

  @override
  String get guessScoreShort => 'Puan';

  @override
  String guessScoreSemantic(String score) {
    return 'Toplam puan $score';
  }

  @override
  String guessHintAction(int points) {
    return 'İpucu aç, $points puan';
  }

  @override
  String guessYearFlapSemantic(String year) {
    return 'Seçilen yıl $year';
  }

  @override
  String get guessMapHintClick => 'Haritaya tıkla, iğneni bırak';

  @override
  String get guessMapHintTap => 'Haritaya dokun, iğneni bırak';

  @override
  String guessResultHintPenaltyShort(String penalty) {
    return 'İpucu −$penalty';
  }

  @override
  String get guessMobileMapExpand => 'Haritayı tam ekran aç';

  @override
  String get playPoolCaption => 'fotoğraf var';

  @override
  String get playPhotosLink => 'Fotoğraflar';

  @override
  String get dailyTodayLeft => 'Bugünün oyunu için kalan süre';

  @override
  String get dailyPlayFree => 'Serbest oyna';

  @override
  String get dailyDoneTitle => 'Bugünlük bu kadar';

  @override
  String dailyFrame(int n) {
    return '$n. kare';
  }

  @override
  String dailyBestFrame(int n, String score) {
    return 'En iyi karen $n. kare, $score puan.';
  }

  @override
  String get dailyTomorrow => 'Yarın 5 yeni fotoğraf var.';

  @override
  String gameOverOutOf(String max) {
    return '$max üzerinden';
  }

  @override
  String gameOverSummaryBest(String max, String best) {
    return '$max üzerinden · En iyi karen $best';
  }

  @override
  String gameOverSummaryBestHardest(String max, String best, String hardest) {
    return '$max üzerinden · En iyi karen $best, en zoru $hardest';
  }

  @override
  String get gameOverPlayAgain => 'Yeniden oyna';

  @override
  String get gameOverSaveScore => 'Skorunu kaydet';

  @override
  String gameOverYouSaid(String year, String detail) {
    return 'Sen $year dedin · $detail';
  }

  @override
  String get gameOverSpotOn => 'tam isabet';

  @override
  String get gameOverStory => 'Hikâyesi';

  @override
  String gameOverStorySemantic(String title) {
    return '$title: hikâyesi';
  }

  @override
  String get gameOverDownloadShort => 'İndir';

  @override
  String get gameOverScoreCardTitle => 'Skor kartın';

  @override
  String get gameOverFramesSemantic => 'Oynadığın kareler';

  @override
  String profileEraBest(String best) {
    return 'En güçlü dönemin $best.';
  }

  @override
  String profileEraWorst(String worst) {
    return '$worst döneminden birkaç oyun ortalamanı yükseltir.';
  }

  @override
  String get profileEditIdentity => 'Adını ve avatarını değiştir';

  @override
  String get profileClose => 'Kapat';

  @override
  String get legalTermsShort => 'Koşullar';

  @override
  String get legalPrivacyShort => 'Gizlilik';

  @override
  String get legalKvkkShort => 'KVKK';

  @override
  String get loginFilmTitle => 'Oyunların kaybolmasın';

  @override
  String get roomNav => 'Arkadaşlarla';

  @override
  String get roomCreateTitle => 'Oda kur';

  @override
  String get roomCreateSubtitle => 'En fazla 10 kişi, herkese aynı 5 fotoğraf';

  @override
  String get roomCreate => 'Odayı kur';

  @override
  String get roomCreating => 'Oda kuruluyor';

  @override
  String get roomTime30s => '30 saniye';

  @override
  String get roomTime1m => '1 dakika';

  @override
  String get roomTime2m => '2 dakika';

  @override
  String get roomKindAiShort => 'AI';

  @override
  String get roomFewPhotos =>
      'Bu seçimle yeterli fotoğraf yok. Seçimi genişlet.';

  @override
  String get roomCodeTitle => 'Kodun mu var?';

  @override
  String get roomCodeHint => 'Arkadaşının gönderdiği 6 karakteri yaz';

  @override
  String get roomCodeRejected => 'Bu karakter kodlarda kullanılmaz';

  @override
  String get roomCodeField => 'Oda kodu, 6 karakter';

  @override
  String get roomEnter => 'Odaya gir';

  @override
  String get roomLookTitle => 'Odada böyle görüneceksin';

  @override
  String get roomNameLabel => 'Odada görünecek adın';

  @override
  String get roomChangeAvatar => 'Avatarı değiştir';

  @override
  String get roomChange => 'Değiştir';

  @override
  String get roomFromProfile => 'Profilinden geliyor';

  @override
  String get roomLobby => 'Lobi';

  @override
  String roomLobbyCount(int max, String here, String ready) {
    String _temp0 = intl.Intl.selectLogic(here, {
      '0': '0\'ı',
      '1': '1\'i',
      '2': '2\'si',
      '3': '3\'ü',
      '4': '4\'ü',
      '5': '5\'i',
      '6': '6\'sı',
      '7': '7\'si',
      '8': '8\'i',
      '9': '9\'u',
      '10': '10\'u',
      'other': '$here',
    });
    String _temp1 = intl.Intl.selectLogic(ready, {
      '0': '0\'ı',
      '1': '1\'i',
      '2': '2\'si',
      '3': '3\'ü',
      '4': '4\'ü',
      '5': '5\'i',
      '6': '6\'sı',
      '7': '7\'si',
      '8': '8\'i',
      '9': '9\'u',
      '10': '10\'u',
      'other': '$ready',
    });
    return '$max kişiden $_temp0 burada, $_temp1 hazır';
  }

  @override
  String roomLobbyCountNoneReady(int max, String here) {
    String _temp0 = intl.Intl.selectLogic(here, {
      '0': '0\'ı',
      '1': '1\'i',
      '2': '2\'si',
      '3': '3\'ü',
      '4': '4\'ü',
      '5': '5\'i',
      '6': '6\'sı',
      '7': '7\'si',
      '8': '8\'i',
      '9': '9\'u',
      '10': '10\'u',
      'other': '$here',
    });
    return '$max kişiden $_temp0 burada, henüz hazır olan yok';
  }

  @override
  String roomLobbyHere(int here) {
    return '$here kişi burada';
  }

  @override
  String roomLobbyReady(String ready) {
    String _temp0 = intl.Intl.selectLogic(ready, {
      '0': '0\'ı',
      '1': '1\'i',
      '2': '2\'si',
      '3': '3\'ü',
      '4': '4\'ü',
      '5': '5\'i',
      '6': '6\'sı',
      '7': '7\'si',
      '8': '8\'i',
      '9': '9\'u',
      '10': '10\'u',
      'other': '$ready',
    });
    return '$_temp0 hazır';
  }

  @override
  String get roomCodeLabel => 'Oda kodu';

  @override
  String get roomCopyLink => 'Linki kopyala';

  @override
  String get roomLinkCopied => 'Link kopyalandı';

  @override
  String get roomLinkCopyFailed => 'Link kopyalanamadı. Kodu elle paylaş.';

  @override
  String get roomWhatsApp => 'WhatsApp\'ta paylaş';

  @override
  String get roomWhatsAppShort => 'WhatsApp';

  @override
  String roomInvite(String code, String link) {
    return 'PastPin\'de odama gel! Kod: $code $link';
  }

  @override
  String get roomShowQr => 'Karekodu göster';

  @override
  String get roomQr => 'Karekod';

  @override
  String get roomClose => 'Kapat';

  @override
  String get roomStatusOwner => 'Oda sahibi';

  @override
  String get roomStatusReady => 'Hazır';

  @override
  String get roomStatusGuest => 'Misafir';

  @override
  String get roomStatusWaiting => 'Bekleniyor';

  @override
  String get roomStatusOffline => 'Bağlantı yok';

  @override
  String get roomYou => 'Sen';

  @override
  String get roomInviteSeat => 'Arkadaşını çağır';

  @override
  String get roomInviteSeatShort => 'Çağır';

  @override
  String get roomInviteSeatSemantic => 'Boş koltuk, linki kopyala';

  @override
  String get roomSettingsTitle => 'Oyun ayarları';

  @override
  String get roomSettingsShort => 'Ayarlar';

  @override
  String get roomSettingsChanged => 'Ayarlar değişti.';

  @override
  String get roomSave => 'Kaydet';

  @override
  String get roomSaving => 'Kaydediliyor';

  @override
  String get roomCancel => 'Vazgeç';

  @override
  String get roomStart => 'Oyunu başlat';

  @override
  String get roomStartNote => 'Herkesi beklemek zorunda değilsin';

  @override
  String get roomStartNeedsTwo => 'En az 2 kişi gerekli';

  @override
  String get roomReady => 'Hazırım';

  @override
  String get roomNotReady => 'Hazır değilim';

  @override
  String get roomLeave => 'Odadan ayrıl';

  @override
  String get roomLeaveShort => 'Ayrıl';

  @override
  String roomNameNotUsed(String name, String current) {
    return '\"$name\" bu odada kullanılamıyor. Adın şimdilik $current.';
  }

  @override
  String get roomNowOwner => 'Artık oda sahibi sensin.';

  @override
  String roomKickSemantic(String name) {
    return '$name adlı oyuncuyu çıkar';
  }

  @override
  String get roomEditMe => 'Adını ve avatarını değiştir';

  @override
  String roomKickTitle(String name) {
    return '$name odadan çıkarılsın mı?';
  }

  @override
  String get roomKickBody => 'Bu odaya yeniden giremez.';

  @override
  String get roomKickConfirm => 'Odadan çıkar';

  @override
  String get roomIdentityTitle => 'Odadaki adın ve avatarın';

  @override
  String get roomIdentityName => 'Odadaki adın';

  @override
  String get roomConnecting => 'Odaya giriliyor';

  @override
  String get roomReconnecting => 'Bağlantı koptu, yeniden bağlanılıyor';

  @override
  String get roomNotFoundTitle => 'Bu odayı bulamadık';

  @override
  String get roomNotFoundBody => 'Kod yanlış olabilir ya da oda kapanmıştır.';

  @override
  String get roomFullTitle => 'Oda dolu';

  @override
  String get roomFullBody =>
      'Bu odada 10 kişi var. Biri ayrılırsa girebilirsin.';

  @override
  String get roomAttemptsTitle => 'Biraz bekle';

  @override
  String roomAttemptsMinutes(int count) {
    return 'Çok fazla yanlış kod denendi. $count dakika sonra tekrar deneyebilirsin.';
  }

  @override
  String roomAttemptsSeconds(int count) {
    return 'Çok fazla yanlış kod denendi. $count saniye sonra tekrar deneyebilirsin.';
  }

  @override
  String get roomAttemptsOver => 'Şimdi tekrar deneyebilirsin.';

  @override
  String get roomOtherTitle => 'Zaten bir odadasın';

  @override
  String roomOtherBody(String code) {
    return '$code kodlu odadasın. Buraya geçersen oradan ayrılırsın.';
  }

  @override
  String roomOtherBodyGame(String code) {
    return '$code kodlu odada oyunun sürüyor. Buraya geçersen oyunun yarıda kalır.';
  }

  @override
  String roomOtherCreateBody(String code) {
    return '$code kodlu odadasın. Yeni oda kurarsan oradan ayrılırsın.';
  }

  @override
  String get roomOtherSwitch => 'Bu odaya geç';

  @override
  String get roomOtherBack => 'Eski odama dön';

  @override
  String get roomRunningTitle => 'Oyun sürüyor';

  @override
  String get roomRunningBody =>
      'Bitince seni kendiliğinden içeri alacağız. Bu sayfayı açık tut.';

  @override
  String get roomFilledTitle => 'Oda doldu';

  @override
  String get roomFilledBody => 'Oyun bitti ama yer kalmadı.';

  @override
  String get roomKickedTitle => 'Odadan çıkarıldın';

  @override
  String get roomKickedBody =>
      'Oda sahibi seni çıkardı. Bu odaya yeniden giremezsin.';

  @override
  String get roomClosedTitle => 'Oda kapandı';

  @override
  String get roomClosedBody => 'Bu odanın süresi doldu.';

  @override
  String get roomLeftTitle => 'Odadan ayrıldın';

  @override
  String get roomLeftBody => 'Başka bir sekmede bu odadan ayrıldın.';

  @override
  String get roomAccountTitle => 'Hesabın değişti';

  @override
  String get roomAccountBody => 'Bu odaya diğer hesabınla girmiştin.';

  @override
  String get roomAccountEnter => 'Bu hesapla gir';

  @override
  String get roomSignedOutTitle => 'Oturumun kapandı';

  @override
  String get roomSignedOutBody => 'Devam etmek için odaya yeniden gir.';

  @override
  String get roomEnterAgain => 'Yeniden gir';

  @override
  String get roomFailedTitle => 'Odaya girilemedi';

  @override
  String get roomRetry => 'Tekrar dene';

  @override
  String get roomOtherRoom => 'Başka oda';

  @override
  String get roomCreateNew => 'Yeni oda kur';

  @override
  String get roomBackIn => 'Odaya dön';

  @override
  String get roomGetReady => 'Hazır ol!';

  @override
  String get roomFirstPhoto => 'İlk fotoğraf geliyor';

  @override
  String roomCountPhotos(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'fotoğraf',
    );
    return '$_temp0';
  }

  @override
  String get roomCountSeconds => 'saniye her tur';

  @override
  String roomCountMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'dakika her tur',
    );
    return '$_temp0';
  }

  @override
  String roomCountPlayers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'oyuncu',
    );
    return '$_temp0';
  }

  @override
  String roomGuessedCount(int done, int all) {
    return '$done / $all';
  }

  @override
  String get roomGuessedWord => 'tahmin etti';

  @override
  String roomGuessedSemantic(int done, int all) {
    return '$all kişiden $done kişi tahmin etti';
  }

  @override
  String roomFaceSemantic(String name, String status) {
    return '$name: $status';
  }

  @override
  String get roomClock => 'Süre';

  @override
  String get roomSentTitle => 'Tahminin gönderildi';

  @override
  String get roomTimeUpBody => 'Bu tur tahmin göndermedin';

  @override
  String roomLeftToGuess(String count) {
    String _temp0 = intl.Intl.selectLogic(count, {
      '1': 'Bir kişi kaldı',
      '2': 'İki kişi kaldı',
      '3': 'Üç kişi kaldı',
      '4': 'Dört kişi kaldı',
      '5': 'Beş kişi kaldı',
      '6': 'Altı kişi kaldı',
      '7': 'Yedi kişi kaldı',
      '8': 'Sekiz kişi kaldı',
      '9': 'Dokuz kişi kaldı',
      'other': '$count kişi kaldı',
    });
    return '$_temp0';
  }

  @override
  String get roomAnswerAfter => 'Cevap onlardan sonra';

  @override
  String get roomThinking => 'düşünüyor';

  @override
  String get roomNoConnection => 'bağlantı yok';

  @override
  String get roomResultComing => 'Sonuç geliyor';

  @override
  String get roomNext => 'Sıradaki';

  @override
  String get roomNextFinish => 'Bitiş';

  @override
  String roomNextSemantic(String label, int seconds) {
    return '$label: $seconds saniye';
  }

  @override
  String roomClosestOne(String name, String km) {
    return 'En yakın: $name, $km km';
  }

  @override
  String roomClosestTwo(String first, String second, String km) {
    return 'En yakın: $first ve $second, $km km';
  }

  @override
  String roomClosestMany(int count, String km) {
    return 'En yakın: $count kişi, $km km';
  }

  @override
  String get roomNobodyGuessed => 'Bu turda kimse tahmin etmedi';

  @override
  String roomRoundPoints(String points) {
    return 'Bu tur $points puan aldın';
  }

  @override
  String get roomRoundNoPoints => 'Bu tur puan alamadın';

  @override
  String roomPlaceNumber(int rank) {
    return '$rank.';
  }

  @override
  String roomPlaceSemantic(int rank) {
    return 'Sıralamadaki yerin: $rank';
  }

  @override
  String get roomRanking => 'Sıralama';

  @override
  String get roomTotal => 'Toplam';

  @override
  String get roomThisRoundSmall => 'bu tur';

  @override
  String get roomGone => 'Ayrıldı';

  @override
  String get roomNoAnswer => 'Cevap gösterilemiyor';

  @override
  String get roomSkip => 'Şimdi geç';

  @override
  String roomMovedUp(int count) {
    return '$count sıra yükseldi';
  }

  @override
  String roomMovedDown(int count) {
    return '$count sıra düştü';
  }

  @override
  String get roomMovedNone => 'yeri aynı';

  @override
  String roomRowSemantic(int rank, String name, String gained, String total) {
    return '$rank. $name, bu tur $gained puan, toplam $total puan';
  }

  @override
  String roomFinalSemantic(int rank, String name, String total) {
    return '$rank. $name, $total puan';
  }

  @override
  String get roomResultMapSemantic =>
      'Sonuç haritası: doğru yer ve herkesin tahmini';

  @override
  String roomWinner(String name) {
    return 'Kazanan $name!';
  }

  @override
  String roomWinnersTwo(String first, String second) {
    return 'Kazananlar $first ve $second!';
  }

  @override
  String get roomTie => 'Berabere!';

  @override
  String get roomRounds => 'Tur tur';

  @override
  String get roomShareResult => 'Sonucu paylaş';

  @override
  String get roomShareHeading => 'PastPin · Arkadaşlarla';

  @override
  String get roomStories => 'Fotoğrafların hikâyesi';

  @override
  String get roomNoStory => 'Bu fotoğrafın hikâyesi yok';

  @override
  String get roomPlayAgain => 'Tekrar oyna';

  @override
  String roomPlayAgainWait(String name) {
    return '$name tekrar başlatınca lobiye döneceksin';
  }

  @override
  String get roomOwnerAway => 'Oda sahibi bekleniyor';

  @override
  String get roomTitleTimeTraveler => 'Zaman Yolcusu';

  @override
  String get roomTitleTimeTravelerWhy => 'Yılda en çok puan';

  @override
  String get roomTitleCompass => 'Pusula';

  @override
  String get roomTitleCompassWhy => 'Konumda en çok puan';

  @override
  String get roomTitleSharpshooter => 'Keskin Nişancı';

  @override
  String get roomTitleSharpshooterWhy => 'Tek turda en yakın tahmin';

  @override
  String get roomTitleLightning => 'Şimşek';

  @override
  String get roomTitleLightningWhy => 'En hızlı tahminler';

  @override
  String get roomTitleComeback => 'Geri Dönüş';

  @override
  String get roomTitleComebackWhy => 'En çok sıra atlayan';

  @override
  String get roomTitleSteady => 'İstikrarlı';

  @override
  String get roomTitleSteadyWhy => 'Turları birbirine en yakın';

  @override
  String get roomLeaveGameTitle => 'Oyundan ayrılmak istiyor musun?';

  @override
  String get roomLeaveGameBody =>
      'Oyun bitmeden geri dönemezsin. Puanın sıralamada kalır.';
}
