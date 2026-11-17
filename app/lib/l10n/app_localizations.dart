import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_tr.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('tr'),
  ];

  /// No description provided for @yearSliderTitle.
  ///
  /// In tr, this message translates to:
  /// **'Ne zaman?'**
  String get yearSliderTitle;

  /// No description provided for @yearSliderMaxPoints.
  ///
  /// In tr, this message translates to:
  /// **'5.000 puan'**
  String get yearSliderMaxPoints;

  /// No description provided for @yearSliderHint.
  ///
  /// In tr, this message translates to:
  /// **'Yıl kaydırıcısı (yakın dönemler daha geniş)'**
  String get yearSliderHint;

  /// No description provided for @yearSliderSemanticLabel.
  ///
  /// In tr, this message translates to:
  /// **'Tahmin edilen yıl'**
  String get yearSliderSemanticLabel;

  /// No description provided for @yearSliderBack10.
  ///
  /// In tr, this message translates to:
  /// **'10 yıl geri'**
  String get yearSliderBack10;

  /// No description provided for @yearSliderBack1.
  ///
  /// In tr, this message translates to:
  /// **'1 yıl geri'**
  String get yearSliderBack1;

  /// No description provided for @yearSliderForward1.
  ///
  /// In tr, this message translates to:
  /// **'1 yıl ileri'**
  String get yearSliderForward1;

  /// No description provided for @yearSliderForward10.
  ///
  /// In tr, this message translates to:
  /// **'10 yıl ileri'**
  String get yearSliderForward10;

  /// No description provided for @eraBc.
  ///
  /// In tr, this message translates to:
  /// **'MÖ'**
  String get eraBc;

  /// No description provided for @eraAd.
  ///
  /// In tr, this message translates to:
  /// **'MS'**
  String get eraAd;

  /// No description provided for @whereTitle.
  ///
  /// In tr, this message translates to:
  /// **'Nerede?'**
  String get whereTitle;

  /// No description provided for @whereMaxPoints.
  ///
  /// In tr, this message translates to:
  /// **'5.000 puan'**
  String get whereMaxPoints;

  /// No description provided for @whereHint.
  ///
  /// In tr, this message translates to:
  /// **'Haritaya tıkla, iğneni bırak. Yakınlaştırıp ince ayar yapabilirsin.'**
  String get whereHint;

  /// No description provided for @whereMapSemanticLabel.
  ///
  /// In tr, this message translates to:
  /// **'Tahmin haritası'**
  String get whereMapSemanticLabel;

  /// No description provided for @whereMapSemanticHint.
  ///
  /// In tr, this message translates to:
  /// **'İğneyi harita merkezine bırak'**
  String get whereMapSemanticHint;

  /// No description provided for @whereZoomIn.
  ///
  /// In tr, this message translates to:
  /// **'Yakınlaştır'**
  String get whereZoomIn;

  /// No description provided for @whereZoomOut.
  ///
  /// In tr, this message translates to:
  /// **'Uzaklaştır'**
  String get whereZoomOut;

  /// No description provided for @whereExpand.
  ///
  /// In tr, this message translates to:
  /// **'Haritayı büyüt'**
  String get whereExpand;

  /// No description provided for @whereLarger.
  ///
  /// In tr, this message translates to:
  /// **'Daha büyük'**
  String get whereLarger;

  /// No description provided for @whereSmaller.
  ///
  /// In tr, this message translates to:
  /// **'Daha küçük'**
  String get whereSmaller;

  /// No description provided for @whereClose.
  ///
  /// In tr, this message translates to:
  /// **'Haritayı kapat'**
  String get whereClose;

  /// No description provided for @whereExpandedPlaceholder.
  ///
  /// In tr, this message translates to:
  /// **'Harita büyütüldü'**
  String get whereExpandedPlaceholder;

  /// No description provided for @whereExpandedPanelSemantic.
  ///
  /// In tr, this message translates to:
  /// **'Büyütülmüş tahmin haritası'**
  String get whereExpandedPanelSemantic;

  /// No description provided for @whereNoPin.
  ///
  /// In tr, this message translates to:
  /// **'Henüz iğne bırakılmadı'**
  String get whereNoPin;

  /// No description provided for @whereNearPlace.
  ///
  /// In tr, this message translates to:
  /// **'{name} civarı'**
  String whereNearPlace(String name);

  /// No description provided for @whereNearestPlace.
  ///
  /// In tr, this message translates to:
  /// **'En yakın: {name}'**
  String whereNearestPlace(String name);

  /// No description provided for @coordNorth.
  ///
  /// In tr, this message translates to:
  /// **'K'**
  String get coordNorth;

  /// No description provided for @coordSouth.
  ///
  /// In tr, this message translates to:
  /// **'G'**
  String get coordSouth;

  /// No description provided for @coordEast.
  ///
  /// In tr, this message translates to:
  /// **'D'**
  String get coordEast;

  /// No description provided for @coordWest.
  ///
  /// In tr, this message translates to:
  /// **'B'**
  String get coordWest;

  /// No description provided for @errorNotAuthenticated.
  ///
  /// In tr, this message translates to:
  /// **'Oturum açılamadı. Sayfayı yenileyip tekrar deneyin.'**
  String get errorNotAuthenticated;

  /// No description provided for @errorGameNotFound.
  ///
  /// In tr, this message translates to:
  /// **'Oyun bulunamadı.'**
  String get errorGameNotFound;

  /// No description provided for @errorRoundNotFound.
  ///
  /// In tr, this message translates to:
  /// **'Tur bulunamadı.'**
  String get errorRoundNotFound;

  /// No description provided for @errorInvalidEra.
  ///
  /// In tr, this message translates to:
  /// **'Seçilen dönem geçersiz.'**
  String get errorInvalidEra;

  /// No description provided for @errorInvalidRegion.
  ///
  /// In tr, this message translates to:
  /// **'Seçilen bölge geçersiz.'**
  String get errorInvalidRegion;

  /// No description provided for @errorInvalidKind.
  ///
  /// In tr, this message translates to:
  /// **'Seçilen görsel türü geçersiz.'**
  String get errorInvalidKind;

  /// No description provided for @errorInvalidTimeLimit.
  ///
  /// In tr, this message translates to:
  /// **'Seçilen süre geçersiz.'**
  String get errorInvalidTimeLimit;

  /// No description provided for @errorInvalidYear.
  ///
  /// In tr, this message translates to:
  /// **'Yıl geçersiz.'**
  String get errorInvalidYear;

  /// No description provided for @errorInvalidLatitude.
  ///
  /// In tr, this message translates to:
  /// **'Konum geçersiz (enlem).'**
  String get errorInvalidLatitude;

  /// No description provided for @errorInvalidLongitude.
  ///
  /// In tr, this message translates to:
  /// **'Konum geçersiz (boylam).'**
  String get errorInvalidLongitude;

  /// No description provided for @errorGuessIncomplete.
  ///
  /// In tr, this message translates to:
  /// **'Tahmin için hem yıl hem konum gerekli.'**
  String get errorGuessIncomplete;

  /// No description provided for @errorGameFinished.
  ///
  /// In tr, this message translates to:
  /// **'Bu oyun bitti.'**
  String get errorGameFinished;

  /// No description provided for @errorGameNotFinished.
  ///
  /// In tr, this message translates to:
  /// **'Bu oyun henüz bitmedi.'**
  String get errorGameNotFinished;

  /// No description provided for @errorRoundAlreadyGuessed.
  ///
  /// In tr, this message translates to:
  /// **'Bu tur için zaten tahmin gönderdiniz.'**
  String get errorRoundAlreadyGuessed;

  /// No description provided for @errorRoundClosed.
  ///
  /// In tr, this message translates to:
  /// **'Bu tur kapandı.'**
  String get errorRoundClosed;

  /// No description provided for @errorNoMoreHints.
  ///
  /// In tr, this message translates to:
  /// **'Açılacak başka ipucu yok.'**
  String get errorNoMoreHints;

  /// No description provided for @errorHintsDisabled.
  ///
  /// In tr, this message translates to:
  /// **'Günlük Meydan Okuma\'da ipucu yok.'**
  String get errorHintsDisabled;

  /// No description provided for @errorNotEnoughImages.
  ///
  /// In tr, this message translates to:
  /// **'Bu filtreyle yeterli görsel yok. Filtreleri genişletin.'**
  String get errorNotEnoughImages;

  /// No description provided for @errorRoundUnavailable.
  ///
  /// In tr, this message translates to:
  /// **'Bu tur şu an kullanılamıyor.'**
  String get errorRoundUnavailable;

  /// No description provided for @errorModeNotSupported.
  ///
  /// In tr, this message translates to:
  /// **'Bu oyun modu desteklenmiyor.'**
  String get errorModeNotSupported;

  /// No description provided for @errorNetworkError.
  ///
  /// In tr, this message translates to:
  /// **'Bağlantı kurulamadı. İnternetinizi kontrol edip tekrar deneyin.'**
  String get errorNetworkError;

  /// No description provided for @errorParseError.
  ///
  /// In tr, this message translates to:
  /// **'Sunucudan beklenmeyen bir yanıt geldi.'**
  String get errorParseError;

  /// No description provided for @errorUnknownGameError.
  ///
  /// In tr, this message translates to:
  /// **'Beklenmeyen bir hata oluştu.'**
  String get errorUnknownGameError;

  /// No description provided for @guessSubtitleFree.
  ///
  /// In tr, this message translates to:
  /// **'Serbest oyun'**
  String get guessSubtitleFree;

  /// No description provided for @guessSubtitleDaily.
  ///
  /// In tr, this message translates to:
  /// **'Günlük meydan okuma · {date}'**
  String guessSubtitleDaily(DateTime date);

  /// No description provided for @guessRoundLabel.
  ///
  /// In tr, this message translates to:
  /// **'Tur'**
  String get guessRoundLabel;

  /// No description provided for @guessRoundValue.
  ///
  /// In tr, this message translates to:
  /// **'{current} / {total}'**
  String guessRoundValue(int current, int total);

  /// No description provided for @guessRoundProgressSemantic.
  ///
  /// In tr, this message translates to:
  /// **'Tur ilerlemesi'**
  String get guessRoundProgressSemantic;

  /// No description provided for @guessScoreLabel.
  ///
  /// In tr, this message translates to:
  /// **'Puan'**
  String get guessScoreLabel;

  /// No description provided for @guessTimeSemantic.
  ///
  /// In tr, this message translates to:
  /// **'Kalan süre {minutes} dakika {seconds} saniye'**
  String guessTimeSemantic(int minutes, int seconds);

  /// No description provided for @guessPhotoTip.
  ///
  /// In tr, this message translates to:
  /// **'Kıyafetlere, mimariye, araçlara ve fotoğrafın dokusuna dikkat et. Konum ve tarih tur sonunda açıklanır.'**
  String get guessPhotoTip;

  /// No description provided for @guessPhotoSemantic.
  ///
  /// In tr, this message translates to:
  /// **'Tahmin edilecek tarihi görsel'**
  String get guessPhotoSemantic;

  /// No description provided for @guessImageLoading.
  ///
  /// In tr, this message translates to:
  /// **'Görsel yükleniyor'**
  String get guessImageLoading;

  /// No description provided for @guessImageError.
  ///
  /// In tr, this message translates to:
  /// **'Görsel yüklenemedi.'**
  String get guessImageError;

  /// No description provided for @guessKindReal.
  ///
  /// In tr, this message translates to:
  /// **'Gerçek arşiv fotoğrafı'**
  String get guessKindReal;

  /// No description provided for @guessKindAi.
  ///
  /// In tr, this message translates to:
  /// **'Yapay zekâ canlandırması'**
  String get guessKindAi;

  /// No description provided for @guessZoomIn.
  ///
  /// In tr, this message translates to:
  /// **'Fotoğrafı yakınlaştır'**
  String get guessZoomIn;

  /// No description provided for @guessZoomOut.
  ///
  /// In tr, this message translates to:
  /// **'Fotoğrafı uzaklaştır'**
  String get guessZoomOut;

  /// No description provided for @guessFullscreen.
  ///
  /// In tr, this message translates to:
  /// **'Tam ekran'**
  String get guessFullscreen;

  /// No description provided for @guessCloseFullscreen.
  ///
  /// In tr, this message translates to:
  /// **'Tam ekranı kapat'**
  String get guessCloseFullscreen;

  /// No description provided for @guessHintButton.
  ///
  /// In tr, this message translates to:
  /// **'İpucu'**
  String get guessHintButton;

  /// No description provided for @guessHintCost.
  ///
  /// In tr, this message translates to:
  /// **'−500'**
  String get guessHintCost;

  /// No description provided for @guessHintsTitle.
  ///
  /// In tr, this message translates to:
  /// **'Açılan ipuçları'**
  String get guessHintsTitle;

  /// No description provided for @guessHintSemantic.
  ///
  /// In tr, this message translates to:
  /// **'İpucu {number}: {title}. {body}'**
  String guessHintSemantic(int number, String title, String body);

  /// No description provided for @guessSubmit.
  ///
  /// In tr, this message translates to:
  /// **'Tahmini gönder'**
  String get guessSubmit;

  /// No description provided for @guessSubmitting.
  ///
  /// In tr, this message translates to:
  /// **'Gönderiliyor…'**
  String get guessSubmitting;

  /// No description provided for @guessResultTimedOut.
  ///
  /// In tr, this message translates to:
  /// **'Süre doldu'**
  String get guessResultTimedOut;

  /// No description provided for @guessResultTimedOutBody.
  ///
  /// In tr, this message translates to:
  /// **'Bu tur için tahmin kaydedilmedi; 0 puan.'**
  String get guessResultTimedOutBody;

  /// No description provided for @guessNextRound.
  ///
  /// In tr, this message translates to:
  /// **'Sonraki tur'**
  String get guessNextRound;

  /// No description provided for @guessLoading.
  ///
  /// In tr, this message translates to:
  /// **'Tur yükleniyor'**
  String get guessLoading;

  /// No description provided for @guessRetry.
  ///
  /// In tr, this message translates to:
  /// **'Tekrar dene'**
  String get guessRetry;

  /// No description provided for @guessConfigErrorTitle.
  ///
  /// In tr, this message translates to:
  /// **'Uygulama yapılandırması eksik'**
  String get guessConfigErrorTitle;

  /// No description provided for @guessCorrectAnswer.
  ///
  /// In tr, this message translates to:
  /// **'DOĞRU CEVAP'**
  String get guessCorrectAnswer;

  /// No description provided for @guessRoundCompleted.
  ///
  /// In tr, this message translates to:
  /// **'Tur {current} / {total} tamamlandı'**
  String guessRoundCompleted(int current, int total);

  /// No description provided for @guessScoreGain.
  ///
  /// In tr, this message translates to:
  /// **'+{points}'**
  String guessScoreGain(String points);

  /// No description provided for @guessScoreGainSemantic.
  ///
  /// In tr, this message translates to:
  /// **'Bu turdan kazanılan {points} puan'**
  String guessScoreGainSemantic(String points);

  /// No description provided for @guessResultThisRound.
  ///
  /// In tr, this message translates to:
  /// **'Bu tur'**
  String get guessResultThisRound;

  /// No description provided for @guessResultOutOf.
  ///
  /// In tr, this message translates to:
  /// **'/ 10.000 puan'**
  String get guessResultOutOf;

  /// No description provided for @guessResultHintPenaltyLine.
  ///
  /// In tr, this message translates to:
  /// **'İpucu cezası −{penalty}'**
  String guessResultHintPenaltyLine(String penalty);

  /// No description provided for @guessResultTimeTitle.
  ///
  /// In tr, this message translates to:
  /// **'Zaman'**
  String get guessResultTimeTitle;

  /// No description provided for @guessResultPlaceTitle.
  ///
  /// In tr, this message translates to:
  /// **'Konum'**
  String get guessResultPlaceTitle;

  /// No description provided for @guessResultPartOf.
  ///
  /// In tr, this message translates to:
  /// **'{score} / 5.000'**
  String guessResultPartOf(String score);

  /// No description provided for @guessResultTimeBarSemantic.
  ///
  /// In tr, this message translates to:
  /// **'Zaman puanı'**
  String get guessResultTimeBarSemantic;

  /// No description provided for @guessResultPlaceBarSemantic.
  ///
  /// In tr, this message translates to:
  /// **'Konum puanı'**
  String get guessResultPlaceBarSemantic;

  /// No description provided for @guessTimelineGuess.
  ///
  /// In tr, this message translates to:
  /// **'Tahmin'**
  String get guessTimelineGuess;

  /// No description provided for @guessTimelineActual.
  ///
  /// In tr, this message translates to:
  /// **'Gerçek'**
  String get guessTimelineActual;

  /// No description provided for @guessYearsOff.
  ///
  /// In tr, this message translates to:
  /// **'{count, plural, =1{1 yıl fark.} other{{count} yıl fark.}}'**
  String guessYearsOff(int count);

  /// No description provided for @guessExactHit.
  ///
  /// In tr, this message translates to:
  /// **'Tam isabet!'**
  String get guessExactHit;

  /// No description provided for @guessInRange.
  ///
  /// In tr, this message translates to:
  /// **'Doğru aralıktasın.'**
  String get guessInRange;

  /// No description provided for @guessRecentTolerance.
  ///
  /// In tr, this message translates to:
  /// **'Yakın dönemlerde tolerans daha dar tutulur.'**
  String get guessRecentTolerance;

  /// No description provided for @guessMapGuessCaption.
  ///
  /// In tr, this message translates to:
  /// **'Tahminin'**
  String get guessMapGuessCaption;

  /// No description provided for @guessMapActualCaption.
  ///
  /// In tr, this message translates to:
  /// **'Gerçek'**
  String get guessMapActualCaption;

  /// No description provided for @guessMapCaptionWithPlace.
  ///
  /// In tr, this message translates to:
  /// **'{label} · {place}'**
  String guessMapCaptionWithPlace(String label, String place);

  /// No description provided for @guessDistanceAway.
  ///
  /// In tr, this message translates to:
  /// **'Tahminin doğru konumdan yaklaşık {km} km uzakta.'**
  String guessDistanceAway(String km);

  /// No description provided for @guessDistancePill.
  ///
  /// In tr, this message translates to:
  /// **'≈ {km} km'**
  String guessDistancePill(String km);

  /// No description provided for @guessNoGuess.
  ///
  /// In tr, this message translates to:
  /// **'Tahmin yapılmadı.'**
  String get guessNoGuess;

  /// No description provided for @guessSeeResults.
  ///
  /// In tr, this message translates to:
  /// **'Sonuçları gör'**
  String get guessSeeResults;

  /// No description provided for @guessResultHintsTitle.
  ///
  /// In tr, this message translates to:
  /// **'Bu karedeki ipuçları'**
  String get guessResultHintsTitle;

  /// No description provided for @guessSourceCredit.
  ///
  /// In tr, this message translates to:
  /// **'Kaynak: {credit}'**
  String guessSourceCredit(String credit);

  /// No description provided for @guessResultSemanticFull.
  ///
  /// In tr, this message translates to:
  /// **'Bu tur {score} puan; zaman {time}, konum {location}; tahminin {km} km uzakta. {years}'**
  String guessResultSemanticFull(
    String score,
    String time,
    String location,
    String km,
    String years,
  );

  /// No description provided for @guessResultSemanticNoGuess.
  ///
  /// In tr, this message translates to:
  /// **'Bu tur {score} puan; zaman {time}, konum {location}; tahmin yapılmadı.'**
  String guessResultSemanticNoGuess(String score, String time, String location);

  /// No description provided for @guessResultMapSemantic.
  ///
  /// In tr, this message translates to:
  /// **'Sonuç haritası: tahmin ve doğru konum'**
  String get guessResultMapSemantic;

  /// No description provided for @gameOverTitle.
  ///
  /// In tr, this message translates to:
  /// **'Oyun bitti'**
  String get gameOverTitle;

  /// No description provided for @gameOverSummaryBest.
  ///
  /// In tr, this message translates to:
  /// **'En iyi turun: {best}.'**
  String gameOverSummaryBest(String best);

  /// No description provided for @gameOverSummaryBestHardest.
  ///
  /// In tr, this message translates to:
  /// **'En iyi turun: {best}. En zorlandığın: {hardest}.'**
  String gameOverSummaryBestHardest(String best, String hardest);

  /// No description provided for @gameOverOutOf.
  ///
  /// In tr, this message translates to:
  /// **'/ {max}'**
  String gameOverOutOf(String max);

  /// No description provided for @gameOverRoundN.
  ///
  /// In tr, this message translates to:
  /// **'Tur {n}'**
  String gameOverRoundN(int n);

  /// No description provided for @gameOverRoundsTitle.
  ///
  /// In tr, this message translates to:
  /// **'Turlar'**
  String get gameOverRoundsTitle;

  /// No description provided for @gameOverColPhoto.
  ///
  /// In tr, this message translates to:
  /// **'KARE'**
  String get gameOverColPhoto;

  /// No description provided for @gameOverColAnswer.
  ///
  /// In tr, this message translates to:
  /// **'DOĞRU CEVAP'**
  String get gameOverColAnswer;

  /// No description provided for @gameOverColGuess.
  ///
  /// In tr, this message translates to:
  /// **'TAHMİNİN'**
  String get gameOverColGuess;

  /// No description provided for @gameOverColYear.
  ///
  /// In tr, this message translates to:
  /// **'YIL'**
  String get gameOverColYear;

  /// No description provided for @gameOverColLocation.
  ///
  /// In tr, this message translates to:
  /// **'KONUM'**
  String get gameOverColLocation;

  /// No description provided for @gameOverColTotal.
  ///
  /// In tr, this message translates to:
  /// **'TOPLAM'**
  String get gameOverColTotal;

  /// No description provided for @gameOverKindReal.
  ///
  /// In tr, this message translates to:
  /// **'Gerçek fotoğraf'**
  String get gameOverKindReal;

  /// No description provided for @gameOverKindAi.
  ///
  /// In tr, this message translates to:
  /// **'AI canlandırma'**
  String get gameOverKindAi;

  /// No description provided for @gameOverNoGuess.
  ///
  /// In tr, this message translates to:
  /// **'Tahmin yok'**
  String get gameOverNoGuess;

  /// No description provided for @gameOverYearsOff.
  ///
  /// In tr, this message translates to:
  /// **'{count, plural, =1{1 yıl} other{{count} yıl}}'**
  String gameOverYearsOff(int count);

  /// No description provided for @gameOverKm.
  ///
  /// In tr, this message translates to:
  /// **'{km} km'**
  String gameOverKm(String km);

  /// No description provided for @gameOverRowSemantic.
  ///
  /// In tr, this message translates to:
  /// **'Tur {round}: {title}, {answerYears}. {guess} Yıl {yearScore} puan, konum {locationScore} puan, toplam {total} puan.'**
  String gameOverRowSemantic(
    int round,
    String title,
    String answerYears,
    String guess,
    String yearScore,
    String locationScore,
    String total,
  );

  /// No description provided for @gameOverGuessSemantic.
  ///
  /// In tr, this message translates to:
  /// **'Tahminin {year}, {detail}.'**
  String gameOverGuessSemantic(String year, String detail);

  /// No description provided for @gameOverPlayFree.
  ///
  /// In tr, this message translates to:
  /// **'Serbest oyna'**
  String get gameOverPlayFree;

  /// No description provided for @gameOverCreating.
  ///
  /// In tr, this message translates to:
  /// **'Oyun hazırlanıyor'**
  String get gameOverCreating;

  /// No description provided for @gameOverLoading.
  ///
  /// In tr, this message translates to:
  /// **'Oyun özeti yükleniyor'**
  String get gameOverLoading;

  /// No description provided for @gameOverScoreCardTitle.
  ///
  /// In tr, this message translates to:
  /// **'Skor kartın'**
  String get gameOverScoreCardTitle;

  /// No description provided for @gameOverModeDaily.
  ///
  /// In tr, this message translates to:
  /// **'Günlük meydan okuma'**
  String get gameOverModeDaily;

  /// No description provided for @gameOverModeFree.
  ///
  /// In tr, this message translates to:
  /// **'Serbest oyun'**
  String get gameOverModeFree;

  /// No description provided for @gameOverDateLong.
  ///
  /// In tr, this message translates to:
  /// **'{date}'**
  String gameOverDateLong(DateTime date);

  /// No description provided for @gameOverDateShort.
  ///
  /// In tr, this message translates to:
  /// **'{date}'**
  String gameOverDateShort(DateTime date);

  /// No description provided for @gameOverShareHeadingDaily.
  ///
  /// In tr, this message translates to:
  /// **'HistoGuessr · Günlük · {date}'**
  String gameOverShareHeadingDaily(String date);

  /// No description provided for @gameOverShareHeadingFree.
  ///
  /// In tr, this message translates to:
  /// **'HistoGuessr · Serbest oyun'**
  String get gameOverShareHeadingFree;

  /// No description provided for @gameOverCardSubtitle.
  ///
  /// In tr, this message translates to:
  /// **'/ {max} · {mode}'**
  String gameOverCardSubtitle(String max, String mode);

  /// No description provided for @gameOverCardFooter.
  ///
  /// In tr, this message translates to:
  /// **'{site} · Sen de dene'**
  String gameOverCardFooter(String site);

  /// No description provided for @gameOverCardSemantic.
  ///
  /// In tr, this message translates to:
  /// **'Paylaşılabilir skor kartı: {date}, {score} puan'**
  String gameOverCardSemantic(String date, String score);

  /// No description provided for @gameOverSquareSemantic.
  ///
  /// In tr, this message translates to:
  /// **'{score} puan'**
  String gameOverSquareSemantic(String score);

  /// No description provided for @gameOverLabelYear.
  ///
  /// In tr, this message translates to:
  /// **'Yıl'**
  String get gameOverLabelYear;

  /// No description provided for @gameOverLabelLocation.
  ///
  /// In tr, this message translates to:
  /// **'Konum'**
  String get gameOverLabelLocation;

  /// No description provided for @gameOverCopyText.
  ///
  /// In tr, this message translates to:
  /// **'Metni kopyala'**
  String get gameOverCopyText;

  /// No description provided for @gameOverDownload.
  ///
  /// In tr, this message translates to:
  /// **'Görseli indir'**
  String get gameOverDownload;

  /// No description provided for @gameOverWhatsapp.
  ///
  /// In tr, this message translates to:
  /// **'WhatsApp'**
  String get gameOverWhatsapp;

  /// No description provided for @gameOverX.
  ///
  /// In tr, this message translates to:
  /// **'X'**
  String get gameOverX;

  /// No description provided for @gameOverCopied.
  ///
  /// In tr, this message translates to:
  /// **'Metin kopyalandı'**
  String get gameOverCopied;

  /// No description provided for @gameOverCopyFailed.
  ///
  /// In tr, this message translates to:
  /// **'Metin kopyalanamadı'**
  String get gameOverCopyFailed;

  /// No description provided for @gameOverDownloadFailed.
  ///
  /// In tr, this message translates to:
  /// **'Görsel indirilemedi'**
  String get gameOverDownloadFailed;

  /// No description provided for @gameOverShareOpenFailed.
  ///
  /// In tr, this message translates to:
  /// **'Paylaşım sayfası açılamadı'**
  String get gameOverShareOpenFailed;

  /// No description provided for @gameOverShareNote.
  ///
  /// In tr, this message translates to:
  /// **'Kart cevapları göstermez; arkadaşların aynı kareleri bozulmadan oynayabilir.'**
  String get gameOverShareNote;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'tr'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'tr':
      return AppLocalizationsTr();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
