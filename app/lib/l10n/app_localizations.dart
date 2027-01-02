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

  /// Opaque cover over the map until its style and place-name language are ready (A12.3).
  ///
  /// In tr, this message translates to:
  /// **'Harita yükleniyor'**
  String get whereMapLoading;

  /// The map did not load after one automatic retry.
  ///
  /// In tr, this message translates to:
  /// **'Harita yüklenemedi'**
  String get whereMapFailed;

  /// Button: build the map again.
  ///
  /// In tr, this message translates to:
  /// **'Tekrar dene'**
  String get whereMapRetry;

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
  /// **'Tahmin et'**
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
  /// **'Doğru cevap'**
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

  /// No description provided for @guessPointsThisRound.
  ///
  /// In tr, this message translates to:
  /// **'puan bu tur'**
  String get guessPointsThisRound;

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

  /// Next to the 'Zaman' title on the desktop result.
  ///
  /// In tr, this message translates to:
  /// **'{count, plural, =1{1 yıl fark} other{{count} yıl fark}}'**
  String guessYearsOffShort(int count);

  /// No description provided for @guessExactHitShort.
  ///
  /// In tr, this message translates to:
  /// **'Tam isabet'**
  String get guessExactHitShort;

  /// No description provided for @guessInRangeShort.
  ///
  /// In tr, this message translates to:
  /// **'Aralıkta'**
  String get guessInRangeShort;

  /// No description provided for @guessNoGuessShort.
  ///
  /// In tr, this message translates to:
  /// **'Tahmin yok'**
  String get guessNoGuessShort;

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

  /// No description provided for @guessDistanceAwayShort.
  ///
  /// In tr, this message translates to:
  /// **'{km} km uzakta'**
  String guessDistanceAwayShort(String km);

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

  /// No description provided for @gameOverRoundN.
  ///
  /// In tr, this message translates to:
  /// **'Tur {n}'**
  String gameOverRoundN(int n);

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

  /// No description provided for @gameOverLoading.
  ///
  /// In tr, this message translates to:
  /// **'Oyun özeti yükleniyor'**
  String get gameOverLoading;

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
  /// **'PastPin · Günlük · {date}'**
  String gameOverShareHeadingDaily(String date);

  /// No description provided for @gameOverShareHeadingFree.
  ///
  /// In tr, this message translates to:
  /// **'PastPin · Serbest oyun'**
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
  /// **'Kopyala'**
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

  /// No description provided for @playTitle.
  ///
  /// In tr, this message translates to:
  /// **'Oyununu kur'**
  String get playTitle;

  /// No description provided for @playSubtitle.
  ///
  /// In tr, this message translates to:
  /// **'5 fotoğraf, en çok {max} puan'**
  String playSubtitle(String max);

  /// No description provided for @playNavPlay.
  ///
  /// In tr, this message translates to:
  /// **'Oyna'**
  String get playNavPlay;

  /// No description provided for @playNavDaily.
  ///
  /// In tr, this message translates to:
  /// **'Günlük'**
  String get playNavDaily;

  /// No description provided for @playEraTitle.
  ///
  /// In tr, this message translates to:
  /// **'Dönem'**
  String get playEraTitle;

  /// No description provided for @playEraHint.
  ///
  /// In tr, this message translates to:
  /// **'Birden fazla seçebilirsin'**
  String get playEraHint;

  /// No description provided for @playEraAll.
  ///
  /// In tr, this message translates to:
  /// **'Tüm dönemler'**
  String get playEraAll;

  /// No description provided for @playRegionTitle.
  ///
  /// In tr, this message translates to:
  /// **'Bölge'**
  String get playRegionTitle;

  /// No description provided for @playRegionHint.
  ///
  /// In tr, this message translates to:
  /// **'Seçersen harita oraya yakınlaşır'**
  String get playRegionHint;

  /// No description provided for @playRegionWorld.
  ///
  /// In tr, this message translates to:
  /// **'Dünya'**
  String get playRegionWorld;

  /// No description provided for @playKindTitle.
  ///
  /// In tr, this message translates to:
  /// **'Fotoğraf türü'**
  String get playKindTitle;

  /// No description provided for @playKindAll.
  ///
  /// In tr, this message translates to:
  /// **'Hepsi'**
  String get playKindAll;

  /// No description provided for @playKindReal.
  ///
  /// In tr, this message translates to:
  /// **'Gerçek'**
  String get playKindReal;

  /// No description provided for @playKindAi.
  ///
  /// In tr, this message translates to:
  /// **'AI canlandırma'**
  String get playKindAi;

  /// No description provided for @playTimeTitle.
  ///
  /// In tr, this message translates to:
  /// **'Tur süresi'**
  String get playTimeTitle;

  /// No description provided for @playTimeNone.
  ///
  /// In tr, this message translates to:
  /// **'Süresiz'**
  String get playTimeNone;

  /// No description provided for @playTime2m.
  ///
  /// In tr, this message translates to:
  /// **'2 dk'**
  String get playTime2m;

  /// No description provided for @playTime1m.
  ///
  /// In tr, this message translates to:
  /// **'1 dk'**
  String get playTime1m;

  /// No description provided for @playTime30s.
  ///
  /// In tr, this message translates to:
  /// **'30 sn'**
  String get playTime30s;

  /// No description provided for @playSummaryTitle.
  ///
  /// In tr, this message translates to:
  /// **'Seçimine uyan'**
  String get playSummaryTitle;

  /// No description provided for @playRowEra.
  ///
  /// In tr, this message translates to:
  /// **'Dönem'**
  String get playRowEra;

  /// No description provided for @playRowRegion.
  ///
  /// In tr, this message translates to:
  /// **'Bölge'**
  String get playRowRegion;

  /// No description provided for @playRowKind.
  ///
  /// In tr, this message translates to:
  /// **'Tür'**
  String get playRowKind;

  /// No description provided for @playRowTime.
  ///
  /// In tr, this message translates to:
  /// **'Süre'**
  String get playRowTime;

  /// No description provided for @playPoolCount.
  ///
  /// In tr, this message translates to:
  /// **'Seçimine uyan {count} fotoğraf var.'**
  String playPoolCount(String count);

  /// No description provided for @playPoolLoading.
  ///
  /// In tr, this message translates to:
  /// **'Fotoğraf sayısı hesaplanıyor'**
  String get playPoolLoading;

  /// No description provided for @playPoolNotEnough.
  ///
  /// In tr, this message translates to:
  /// **'Bu seçimle yeterli fotoğraf yok. Seçimini genişlet.'**
  String get playPoolNotEnough;

  /// No description provided for @playPoolError.
  ///
  /// In tr, this message translates to:
  /// **'Fotoğraf sayısı alınamadı. Seçimini değiştirip tekrar dene.'**
  String get playPoolError;

  /// No description provided for @playStart.
  ///
  /// In tr, this message translates to:
  /// **'Oyunu başlat'**
  String get playStart;

  /// No description provided for @playStarting.
  ///
  /// In tr, this message translates to:
  /// **'Oyun hazırlanıyor'**
  String get playStarting;

  /// No description provided for @playOptionsError.
  ///
  /// In tr, this message translates to:
  /// **'Filtre listesi yüklenemedi.'**
  String get playOptionsError;

  /// No description provided for @playRetry.
  ///
  /// In tr, this message translates to:
  /// **'Tekrar dene'**
  String get playRetry;

  /// No description provided for @eraAncient.
  ///
  /// In tr, this message translates to:
  /// **'Antik'**
  String get eraAncient;

  /// No description provided for @eraAncientRange.
  ///
  /// In tr, this message translates to:
  /// **'MÖ 3000–500'**
  String get eraAncientRange;

  /// No description provided for @eraMedieval.
  ///
  /// In tr, this message translates to:
  /// **'Orta Çağ'**
  String get eraMedieval;

  /// No description provided for @eraMedievalRange.
  ///
  /// In tr, this message translates to:
  /// **'500–1500'**
  String get eraMedievalRange;

  /// No description provided for @eraEarlyModern.
  ///
  /// In tr, this message translates to:
  /// **'Erken modern'**
  String get eraEarlyModern;

  /// No description provided for @eraEarlyModernRange.
  ///
  /// In tr, this message translates to:
  /// **'1500–1800'**
  String get eraEarlyModernRange;

  /// No description provided for @eraNineteenthCentury.
  ///
  /// In tr, this message translates to:
  /// **'19. yüzyıl'**
  String get eraNineteenthCentury;

  /// No description provided for @eraNineteenthCenturyRange.
  ///
  /// In tr, this message translates to:
  /// **'1800–1900'**
  String get eraNineteenthCenturyRange;

  /// No description provided for @eraEarlyTwentieth.
  ///
  /// In tr, this message translates to:
  /// **'1900–1950'**
  String get eraEarlyTwentieth;

  /// No description provided for @eraModern.
  ///
  /// In tr, this message translates to:
  /// **'1950–bugün'**
  String get eraModern;

  /// No description provided for @regionTurkey.
  ///
  /// In tr, this message translates to:
  /// **'Türkiye'**
  String get regionTurkey;

  /// No description provided for @regionEurope.
  ///
  /// In tr, this message translates to:
  /// **'Avrupa'**
  String get regionEurope;

  /// No description provided for @regionMiddleEast.
  ///
  /// In tr, this message translates to:
  /// **'Orta Doğu'**
  String get regionMiddleEast;

  /// No description provided for @regionAsia.
  ///
  /// In tr, this message translates to:
  /// **'Asya'**
  String get regionAsia;

  /// No description provided for @regionAfrica.
  ///
  /// In tr, this message translates to:
  /// **'Afrika'**
  String get regionAfrica;

  /// No description provided for @regionAmericas.
  ///
  /// In tr, this message translates to:
  /// **'Amerika'**
  String get regionAmericas;

  /// No description provided for @regionOceania.
  ///
  /// In tr, this message translates to:
  /// **'Okyanusya'**
  String get regionOceania;

  /// No description provided for @dailyDateLine.
  ///
  /// In tr, this message translates to:
  /// **'{date}'**
  String dailyDateLine(DateTime date);

  /// No description provided for @dailyTitle.
  ///
  /// In tr, this message translates to:
  /// **'Günlük oyun'**
  String get dailyTitle;

  /// No description provided for @dailySubtitle.
  ///
  /// In tr, this message translates to:
  /// **'Herkese aynı 5 kare. Günde tek hakkın var.'**
  String get dailySubtitle;

  /// No description provided for @dailyTileRoundsTitle.
  ///
  /// In tr, this message translates to:
  /// **'5 kare'**
  String get dailyTileRoundsTitle;

  /// No description provided for @dailyTileRoundsBody.
  ///
  /// In tr, this message translates to:
  /// **'en çok {max} puan'**
  String dailyTileRoundsBody(String max);

  /// No description provided for @dailyTileTimeTitle.
  ///
  /// In tr, this message translates to:
  /// **'2 dakika'**
  String get dailyTileTimeTitle;

  /// No description provided for @dailyTileTimeBody.
  ///
  /// In tr, this message translates to:
  /// **'her kare için'**
  String get dailyTileTimeBody;

  /// No description provided for @dailyTileHintsTitle.
  ///
  /// In tr, this message translates to:
  /// **'İpucu yok'**
  String get dailyTileHintsTitle;

  /// No description provided for @dailyTileHintsBody.
  ///
  /// In tr, this message translates to:
  /// **'herkes eşit'**
  String get dailyTileHintsBody;

  /// No description provided for @dailyStart.
  ///
  /// In tr, this message translates to:
  /// **'Başla'**
  String get dailyStart;

  /// No description provided for @dailyContinue.
  ///
  /// In tr, this message translates to:
  /// **'Devam et'**
  String get dailyContinue;

  /// No description provided for @dailyProgress.
  ///
  /// In tr, this message translates to:
  /// **'{done} / {total} kare tamamlandı'**
  String dailyProgress(int done, int total);

  /// No description provided for @dailySlotSemantic.
  ///
  /// In tr, this message translates to:
  /// **'Kare {n}'**
  String dailySlotSemantic(int n);

  /// No description provided for @dailySlotDoneSemantic.
  ///
  /// In tr, this message translates to:
  /// **'Kare {n} tamamlandı'**
  String dailySlotDoneSemantic(int n);

  /// No description provided for @dailyYourScore.
  ///
  /// In tr, this message translates to:
  /// **'Bugünkü puanın'**
  String get dailyYourScore;

  /// No description provided for @dailyShare.
  ///
  /// In tr, this message translates to:
  /// **'Sonucu paylaş'**
  String get dailyShare;

  /// No description provided for @dailyViewAnswers.
  ///
  /// In tr, this message translates to:
  /// **'Cevapları gör'**
  String get dailyViewAnswers;

  /// No description provided for @dailyNextIn.
  ///
  /// In tr, this message translates to:
  /// **'Sonraki oyuna kalan süre'**
  String get dailyNextIn;

  /// No description provided for @dailyCountdownSemantic.
  ///
  /// In tr, this message translates to:
  /// **'{time} kaldı'**
  String dailyCountdownSemantic(String time);

  /// No description provided for @dailyWhileWaiting.
  ///
  /// In tr, this message translates to:
  /// **'Beklerken serbest oyna'**
  String get dailyWhileWaiting;

  /// No description provided for @dailyRetry.
  ///
  /// In tr, this message translates to:
  /// **'Tekrar dene'**
  String get dailyRetry;

  /// No description provided for @dailyLoading.
  ///
  /// In tr, this message translates to:
  /// **'Günlük durum yükleniyor'**
  String get dailyLoading;

  /// No description provided for @dailyBackToDaily.
  ///
  /// In tr, this message translates to:
  /// **'Günlük sayfasına dön'**
  String get dailyBackToDaily;

  /// No description provided for @loginTitle.
  ///
  /// In tr, this message translates to:
  /// **'Skorunu kaydet'**
  String get loginTitle;

  /// No description provided for @loginSubtitle.
  ///
  /// In tr, this message translates to:
  /// **'Puanların, günlük serin ve dönem başarın profilinde birikir.'**
  String get loginSubtitle;

  /// No description provided for @loginGoogle.
  ///
  /// In tr, this message translates to:
  /// **'Google ile devam et'**
  String get loginGoogle;

  /// No description provided for @loginOr.
  ///
  /// In tr, this message translates to:
  /// **'veya'**
  String get loginOr;

  /// No description provided for @loginEmailLabel.
  ///
  /// In tr, this message translates to:
  /// **'E-posta adresin'**
  String get loginEmailLabel;

  /// No description provided for @loginEmailHint.
  ///
  /// In tr, this message translates to:
  /// **'ad@ornek.com'**
  String get loginEmailHint;

  /// No description provided for @loginEmailInvalid.
  ///
  /// In tr, this message translates to:
  /// **'Geçerli bir e-posta adresi yaz.'**
  String get loginEmailInvalid;

  /// No description provided for @loginSend.
  ///
  /// In tr, this message translates to:
  /// **'Giriş kodu gönder'**
  String get loginSend;

  /// No description provided for @loginSending.
  ///
  /// In tr, this message translates to:
  /// **'Gönderiliyor…'**
  String get loginSending;

  /// No description provided for @loginSendCooldown.
  ///
  /// In tr, this message translates to:
  /// **'Tekrar gönder ({seconds} sn)'**
  String loginSendCooldown(int seconds);

  /// No description provided for @loginNoPassword.
  ///
  /// In tr, this message translates to:
  /// **'Şifre yok, e-postana tek kullanımlık kod gelir.'**
  String get loginNoPassword;

  /// No description provided for @loginGuestEmailNote.
  ///
  /// In tr, this message translates to:
  /// **'Adres bir hesaba aitse misafir oyunların oraya aktarılır.'**
  String get loginGuestEmailNote;

  /// No description provided for @loginSentTitle.
  ///
  /// In tr, this message translates to:
  /// **'Kod gönderildi'**
  String get loginSentTitle;

  /// No description provided for @loginSentBody.
  ///
  /// In tr, this message translates to:
  /// **'{email} adresine 6 haneli bir kod yolladık. Kodu buraya yaz. 15 dakika geçerli.'**
  String loginSentBody(String email);

  /// No description provided for @loginCodeLabel.
  ///
  /// In tr, this message translates to:
  /// **'6 haneli kod'**
  String get loginCodeLabel;

  /// No description provided for @loginCodeIncomplete.
  ///
  /// In tr, this message translates to:
  /// **'6 haneli kodu yaz.'**
  String get loginCodeIncomplete;

  /// No description provided for @loginCodeSubmit.
  ///
  /// In tr, this message translates to:
  /// **'Giriş yap'**
  String get loginCodeSubmit;

  /// No description provided for @loginCodeChecking.
  ///
  /// In tr, this message translates to:
  /// **'Kontrol ediliyor…'**
  String get loginCodeChecking;

  /// No description provided for @loginResend.
  ///
  /// In tr, this message translates to:
  /// **'Tekrar gönder'**
  String get loginResend;

  /// No description provided for @loginCodeBack.
  ///
  /// In tr, this message translates to:
  /// **'Geri dön'**
  String get loginCodeBack;

  /// No description provided for @authErrorInvalidCode.
  ///
  /// In tr, this message translates to:
  /// **'Kod yanlış ya da süresi dolmuş. Kontrol et ya da yeni bir kod iste.'**
  String get authErrorInvalidCode;

  /// No description provided for @loginUseOther.
  ///
  /// In tr, this message translates to:
  /// **'Farklı bir adres kullan'**
  String get loginUseOther;

  /// No description provided for @loginGuest.
  ///
  /// In tr, this message translates to:
  /// **'Misafir olarak devam et'**
  String get loginGuest;

  /// No description provided for @loginLegal.
  ///
  /// In tr, this message translates to:
  /// **'Devam ederek Kullanım Koşulları\'nı ve Gizlilik Politikası\'nı kabul etmiş olursun.'**
  String get loginLegal;

  /// No description provided for @legalTerms.
  ///
  /// In tr, this message translates to:
  /// **'Kullanım Koşulları'**
  String get legalTerms;

  /// No description provided for @legalPrivacy.
  ///
  /// In tr, this message translates to:
  /// **'Gizlilik Politikası'**
  String get legalPrivacy;

  /// No description provided for @legalKvkk.
  ///
  /// In tr, this message translates to:
  /// **'KVKK aydınlatma metni'**
  String get legalKvkk;

  /// No description provided for @legalKvkkLead.
  ///
  /// In tr, this message translates to:
  /// **'Kişisel verilerinin işlenmesi hakkında bilgi:'**
  String get legalKvkkLead;

  /// No description provided for @legalOpensInNewTab.
  ///
  /// In tr, this message translates to:
  /// **'yeni sekmede açılır'**
  String get legalOpensInNewTab;

  /// No description provided for @loginClose.
  ///
  /// In tr, this message translates to:
  /// **'Kapat'**
  String get loginClose;

  /// No description provided for @loginAlreadySignedIn.
  ///
  /// In tr, this message translates to:
  /// **'Zaten giriş yaptın.'**
  String get loginAlreadySignedIn;

  /// No description provided for @authCallbackWorking.
  ///
  /// In tr, this message translates to:
  /// **'Giriş tamamlanıyor…'**
  String get authCallbackWorking;

  /// No description provided for @authConflictTitle.
  ///
  /// In tr, this message translates to:
  /// **'Bu Google hesabı zaten kayıtlı'**
  String get authConflictTitle;

  /// No description provided for @authConflictBody.
  ///
  /// In tr, this message translates to:
  /// **'Bu Google hesabı başka bir PastPin hesabına bağlı. İstersen o hesapla giriş yapabilirsin.'**
  String get authConflictBody;

  /// No description provided for @authConflictWarning.
  ///
  /// In tr, this message translates to:
  /// **'Misafir oyunların bu hesaba aktarılacak.'**
  String get authConflictWarning;

  /// No description provided for @authConflictSignIn.
  ///
  /// In tr, this message translates to:
  /// **'Bu hesapla giriş yap'**
  String get authConflictSignIn;

  /// No description provided for @authConflictCancel.
  ///
  /// In tr, this message translates to:
  /// **'Vazgeç'**
  String get authConflictCancel;

  /// No description provided for @authFailedTitle.
  ///
  /// In tr, this message translates to:
  /// **'Giriş tamamlanamadı'**
  String get authFailedTitle;

  /// No description provided for @authBackToLogin.
  ///
  /// In tr, this message translates to:
  /// **'Giriş sayfasına dön'**
  String get authBackToLogin;

  /// No description provided for @authErrorRateLimited.
  ///
  /// In tr, this message translates to:
  /// **'Çok fazla deneme yapıldı. Biraz bekleyip tekrar dene.'**
  String get authErrorRateLimited;

  /// No description provided for @authErrorInvalidEmail.
  ///
  /// In tr, this message translates to:
  /// **'Geçerli bir e-posta adresi yaz.'**
  String get authErrorInvalidEmail;

  /// No description provided for @authErrorIdentityConflict.
  ///
  /// In tr, this message translates to:
  /// **'Bu hesap başka bir kullanıcıya bağlı.'**
  String get authErrorIdentityConflict;

  /// No description provided for @authErrorExpiredLink.
  ///
  /// In tr, this message translates to:
  /// **'Bu girişin süresi dolmuş ya da daha önce tamamlanmış. Yeniden giriş yap.'**
  String get authErrorExpiredLink;

  /// No description provided for @authErrorWrongBrowser.
  ///
  /// In tr, this message translates to:
  /// **'Giriş bu tarayıcıda tamamlanamadı. Girişi başlattığın tarayıcıda yeniden dene.'**
  String get authErrorWrongBrowser;

  /// No description provided for @authErrorCancelled.
  ///
  /// In tr, this message translates to:
  /// **'Giriş iptal edildi.'**
  String get authErrorCancelled;

  /// No description provided for @authErrorProviderUnavailable.
  ///
  /// In tr, this message translates to:
  /// **'Bu giriş yöntemi şu an kullanılamıyor.'**
  String get authErrorProviderUnavailable;

  /// No description provided for @authErrorNetwork.
  ///
  /// In tr, this message translates to:
  /// **'Bağlantı kurulamadı. İnternetini kontrol edip tekrar dene.'**
  String get authErrorNetwork;

  /// No description provided for @authErrorUnknown.
  ///
  /// In tr, this message translates to:
  /// **'Giriş yapılamadı. Biraz sonra tekrar dene.'**
  String get authErrorUnknown;

  /// No description provided for @authSignIn.
  ///
  /// In tr, this message translates to:
  /// **'Giriş yap'**
  String get authSignIn;

  /// No description provided for @authMenuLabel.
  ///
  /// In tr, this message translates to:
  /// **'Hesap menüsü'**
  String get authMenuLabel;

  /// No description provided for @authSignOut.
  ///
  /// In tr, this message translates to:
  /// **'Çıkış yap'**
  String get authSignOut;

  /// No description provided for @sessionErrorMessage.
  ///
  /// In tr, this message translates to:
  /// **'Bağlantı kurulamadı. Biraz sonra tekrar dene.'**
  String get sessionErrorMessage;

  /// No description provided for @sessionRetry.
  ///
  /// In tr, this message translates to:
  /// **'Tekrar dene'**
  String get sessionRetry;

  /// No description provided for @sessionLoading.
  ///
  /// In tr, this message translates to:
  /// **'Bağlanılıyor'**
  String get sessionLoading;

  /// No description provided for @captchaFailedMessage.
  ///
  /// In tr, this message translates to:
  /// **'Güvenlik doğrulaması tamamlanamadı. Sayfayı yenileyip tekrar dene.'**
  String get captchaFailedMessage;

  /// No description provided for @captchaScriptBlocked.
  ///
  /// In tr, this message translates to:
  /// **'Doğrulama kutusu yüklenemedi. Reklam/izleyici engelleyicini kapatıp sayfayı yenile.'**
  String get captchaScriptBlocked;

  /// No description provided for @captchaChallengeTitle.
  ///
  /// In tr, this message translates to:
  /// **'Güvenlik doğrulaması'**
  String get captchaChallengeTitle;

  /// No description provided for @captchaChallengeSemantic.
  ///
  /// In tr, this message translates to:
  /// **'Güvenlik doğrulaması gerekiyor. Ekranın altındaki kutuyu işaretle.'**
  String get captchaChallengeSemantic;

  /// No description provided for @errorNotAnonymous.
  ///
  /// In tr, this message translates to:
  /// **'Bu işlem yalnızca misafir oturumu için geçerli.'**
  String get errorNotAnonymous;

  /// No description provided for @errorNotPermanent.
  ///
  /// In tr, this message translates to:
  /// **'Oyunları aktarmak için bir hesapla giriş yapmalısın.'**
  String get errorNotPermanent;

  /// No description provided for @errorTooManyTickets.
  ///
  /// In tr, this message translates to:
  /// **'Çok fazla aktarım isteği. Biraz sonra tekrar dene.'**
  String get errorTooManyTickets;

  /// No description provided for @errorTicketInvalid.
  ///
  /// In tr, this message translates to:
  /// **'Misafir oyunları aktarılamadı.'**
  String get errorTicketInvalid;

  /// No description provided for @mergeMoved.
  ///
  /// In tr, this message translates to:
  /// **'{count, plural, =1{Misafir oyunlarından 1 tanesi hesabına aktarıldı.} other{Misafir oyunlarından {count} tanesi hesabına aktarıldı.}}'**
  String mergeMoved(int count);

  /// No description provided for @mergeSkippedDaily.
  ///
  /// In tr, this message translates to:
  /// **'Aynı güne ait günlük oyun aktarılmadı.'**
  String get mergeSkippedDaily;

  /// No description provided for @mergeFailed.
  ///
  /// In tr, this message translates to:
  /// **'Misafir oyunları aktarılamadı.'**
  String get mergeFailed;

  /// No description provided for @errorConfirmMismatch.
  ///
  /// In tr, this message translates to:
  /// **'Onay kelimesi doğru değil.'**
  String get errorConfirmMismatch;

  /// No description provided for @errorReauthRequired.
  ///
  /// In tr, this message translates to:
  /// **'Güvenlik için tekrar giriş yapman gerekiyor.'**
  String get errorReauthRequired;

  /// No description provided for @errorAdminAccount.
  ///
  /// In tr, this message translates to:
  /// **'Yönetici hesapları buradan silinemez. Önce yönetici yetkisinin kaldırılması gerekir.'**
  String get errorAdminAccount;

  /// No description provided for @errorInvalidDisplayName.
  ///
  /// In tr, this message translates to:
  /// **'Görünen ad 2–30 karakter olmalı ve kontrol karakteri içermemeli.'**
  String get errorInvalidDisplayName;

  /// No description provided for @loginReauthTitle.
  ///
  /// In tr, this message translates to:
  /// **'Güvenlik için tekrar giriş yap'**
  String get loginReauthTitle;

  /// No description provided for @loginReauthBody.
  ///
  /// In tr, this message translates to:
  /// **'Bu işlem için kimliğini yeniden doğrulaman gerekiyor. Giriş yaptıktan sonra profiline dönersin ve işlemi sen tekrar başlatırsın.'**
  String get loginReauthBody;

  /// No description provided for @authProfile.
  ///
  /// In tr, this message translates to:
  /// **'Profil'**
  String get authProfile;

  /// No description provided for @accountDeleted.
  ///
  /// In tr, this message translates to:
  /// **'Hesabın silindi.'**
  String get accountDeleted;

  /// No description provided for @profileMemberSince.
  ///
  /// In tr, this message translates to:
  /// **'{date}\'dan beri oynuyor'**
  String profileMemberSince(String date);

  /// No description provided for @profileAvatarSemantic.
  ///
  /// In tr, this message translates to:
  /// **'Profil resmi'**
  String get profileAvatarSemantic;

  /// No description provided for @profileNoName.
  ///
  /// In tr, this message translates to:
  /// **'Oyuncu'**
  String get profileNoName;

  /// No description provided for @profileSettings.
  ///
  /// In tr, this message translates to:
  /// **'Ayarlar'**
  String get profileSettings;

  /// No description provided for @profileSave.
  ///
  /// In tr, this message translates to:
  /// **'Kaydet'**
  String get profileSave;

  /// No description provided for @profileSaving.
  ///
  /// In tr, this message translates to:
  /// **'Kaydediliyor…'**
  String get profileSaving;

  /// No description provided for @profileSaved.
  ///
  /// In tr, this message translates to:
  /// **'Kaydedildi.'**
  String get profileSaved;

  /// No description provided for @identitySetupTitle.
  ///
  /// In tr, this message translates to:
  /// **'Takma adını ve avatarını seç'**
  String get identitySetupTitle;

  /// No description provided for @identitySetupBody.
  ///
  /// In tr, this message translates to:
  /// **'Diğer oyuncular seni bu adla ve avatarla görecek. Hazır gelen seçimle devam edebilir ya da değiştirebilirsin; profilinden her zaman güncelleyebilirsin.'**
  String get identitySetupBody;

  /// No description provided for @identitySetupContinue.
  ///
  /// In tr, this message translates to:
  /// **'Devam'**
  String get identitySetupContinue;

  /// No description provided for @identitySaving.
  ///
  /// In tr, this message translates to:
  /// **'Kaydediliyor…'**
  String get identitySaving;

  /// No description provided for @identitySectionTitle.
  ///
  /// In tr, this message translates to:
  /// **'Takma ad ve avatar'**
  String get identitySectionTitle;

  /// No description provided for @identityAvatarLabel.
  ///
  /// In tr, this message translates to:
  /// **'Avatar'**
  String get identityAvatarLabel;

  /// No description provided for @identityAvatarItem.
  ///
  /// In tr, this message translates to:
  /// **'Avatar {number} / {total}'**
  String identityAvatarItem(int number, int total);

  /// No description provided for @identityAvatarPreview.
  ///
  /// In tr, this message translates to:
  /// **'Seçili avatar {number}'**
  String identityAvatarPreview(int number);

  /// No description provided for @identityNicknameLabel.
  ///
  /// In tr, this message translates to:
  /// **'Takma ad'**
  String get identityNicknameLabel;

  /// No description provided for @identityNicknameHint.
  ///
  /// In tr, this message translates to:
  /// **'Örn. Kâşif Ada'**
  String get identityNicknameHint;

  /// No description provided for @identityNicknameRules.
  ///
  /// In tr, this message translates to:
  /// **'3–20 karakter; harf, rakam, boşluk, _ . - kullanılabilir.'**
  String get identityNicknameRules;

  /// No description provided for @identityChecking.
  ///
  /// In tr, this message translates to:
  /// **'Kontrol ediliyor…'**
  String get identityChecking;

  /// No description provided for @identityAvailable.
  ///
  /// In tr, this message translates to:
  /// **'Bu ad kullanılabilir.'**
  String get identityAvailable;

  /// No description provided for @identityNameTooShort.
  ///
  /// In tr, this message translates to:
  /// **'En az 3 karakter olmalı.'**
  String get identityNameTooShort;

  /// No description provided for @identityNameTooLong.
  ///
  /// In tr, this message translates to:
  /// **'En çok 20 karakter olabilir.'**
  String get identityNameTooLong;

  /// No description provided for @identityNameBadCharacter.
  ///
  /// In tr, this message translates to:
  /// **'Yalnız harf, rakam, boşluk ve _ . - kullanılabilir.'**
  String get identityNameBadCharacter;

  /// No description provided for @identityNameNoLetter.
  ///
  /// In tr, this message translates to:
  /// **'En az bir harf içermeli.'**
  String get identityNameNoLetter;

  /// No description provided for @identityChangesLeft.
  ///
  /// In tr, this message translates to:
  /// **'{count, plural, =0{Bu ay takma ad değiştirme hakkın kalmadı.} =1{Takma adını 30 gün içinde 1 kez daha değiştirebilirsin.} other{Takma adını 30 gün içinde {count} kez daha değiştirebilirsin.}}'**
  String identityChangesLeft(int count);

  /// No description provided for @identityNextChange.
  ///
  /// In tr, this message translates to:
  /// **'Takma adını {date} tarihinden sonra yeniden değiştirebilirsin. Avatarını istediğin zaman değiştirebilirsin.'**
  String identityNextChange(String date);

  /// No description provided for @identityPublicNote.
  ///
  /// In tr, this message translates to:
  /// **'Takma adın ve avatarın diğer oyunculara görünebilir; e-posta adresin görünmez.'**
  String get identityPublicNote;

  /// No description provided for @errorNicknameInvalid.
  ///
  /// In tr, this message translates to:
  /// **'Takma ad 3–20 karakter olmalı; harf, rakam, boşluk ve _ . - kullanılabilir.'**
  String get errorNicknameInvalid;

  /// No description provided for @errorNicknameReserved.
  ///
  /// In tr, this message translates to:
  /// **'Bu ad kullanılamaz. Başka bir ad dene.'**
  String get errorNicknameReserved;

  /// No description provided for @errorNicknameTaken.
  ///
  /// In tr, this message translates to:
  /// **'Bu ad başka bir oyuncuda. Başka bir ad dene.'**
  String get errorNicknameTaken;

  /// No description provided for @errorNicknameRateLimited.
  ///
  /// In tr, this message translates to:
  /// **'Takma adını 30 günde en çok 3 kez değiştirebilirsin.'**
  String get errorNicknameRateLimited;

  /// No description provided for @errorNicknameCheckLimited.
  ///
  /// In tr, this message translates to:
  /// **'Çok sık kontrol ettin. Biraz bekleyip tekrar dene.'**
  String get errorNicknameCheckLimited;

  /// No description provided for @errorAvatarInvalid.
  ///
  /// In tr, this message translates to:
  /// **'Bu avatar seçilemiyor.'**
  String get errorAvatarInvalid;

  /// No description provided for @errorRoomNotFound.
  ///
  /// In tr, this message translates to:
  /// **'Oda bulunamadı ya da artık bu odada değilsin.'**
  String get errorRoomNotFound;

  /// No description provided for @errorPlayerNotFound.
  ///
  /// In tr, this message translates to:
  /// **'Bu oyuncu artık odada değil.'**
  String get errorPlayerNotFound;

  /// No description provided for @errorNotRoomOwner.
  ///
  /// In tr, this message translates to:
  /// **'Bunu yalnız oda sahibi yapabilir.'**
  String get errorNotRoomOwner;

  /// No description provided for @errorRoomNotInLobby.
  ///
  /// In tr, this message translates to:
  /// **'Oyun başladı; bunu lobide yapabilirsin.'**
  String get errorRoomNotInLobby;

  /// No description provided for @errorRoomIsClosed.
  ///
  /// In tr, this message translates to:
  /// **'Bu oda kapandı.'**
  String get errorRoomIsClosed;

  /// No description provided for @errorNotGuest.
  ///
  /// In tr, this message translates to:
  /// **'Hesabın var: adını ve avatarını profilinden değiştirebilirsin.'**
  String get errorNotGuest;

  /// No description provided for @errorCannotKickSelf.
  ///
  /// In tr, this message translates to:
  /// **'Kendini odadan çıkaramazsın; odadan ayrılabilirsin.'**
  String get errorCannotKickSelf;

  /// No description provided for @errorRoomCreateLimited.
  ///
  /// In tr, this message translates to:
  /// **'Kısa sürede çok fazla oda açtın. Biraz bekleyip tekrar dene.'**
  String get errorRoomCreateLimited;

  /// No description provided for @errorRoomUnavailable.
  ///
  /// In tr, this message translates to:
  /// **'Şu an oda açılamadı. Tekrar dene.'**
  String get errorRoomUnavailable;

  /// No description provided for @errorNotEnoughPlayers.
  ///
  /// In tr, this message translates to:
  /// **'Oyunu başlatmak için en az 2 bağlı oyuncu gerekir.'**
  String get errorNotEnoughPlayers;

  /// No description provided for @errorRoomExpiring.
  ///
  /// In tr, this message translates to:
  /// **'Bu odanın süresi dolmak üzere. Yeni bir oda aç.'**
  String get errorRoomExpiring;

  /// No description provided for @errorTooEarly.
  ///
  /// In tr, this message translates to:
  /// **'Sonucu birkaç saniye sonra geçebilirsin.'**
  String get errorTooEarly;

  /// No description provided for @errorInvalidReady.
  ///
  /// In tr, this message translates to:
  /// **'Hazır bilgisi geçersiz.'**
  String get errorInvalidReady;

  /// No description provided for @profileLanguage.
  ///
  /// In tr, this message translates to:
  /// **'Dil'**
  String get profileLanguage;

  /// No description provided for @profileLanguageTr.
  ///
  /// In tr, this message translates to:
  /// **'Türkçe'**
  String get profileLanguageTr;

  /// No description provided for @profileLanguageEn.
  ///
  /// In tr, this message translates to:
  /// **'English'**
  String get profileLanguageEn;

  /// No description provided for @profileExport.
  ///
  /// In tr, this message translates to:
  /// **'Verilerimi indir'**
  String get profileExport;

  /// No description provided for @profileExporting.
  ///
  /// In tr, this message translates to:
  /// **'Hazırlanıyor…'**
  String get profileExporting;

  /// No description provided for @profileExported.
  ///
  /// In tr, this message translates to:
  /// **'Verilerin indirildi.'**
  String get profileExported;

  /// No description provided for @profileExportFailed.
  ///
  /// In tr, this message translates to:
  /// **'Dosya indirilemedi. Tekrar dene.'**
  String get profileExportFailed;

  /// No description provided for @profileDelete.
  ///
  /// In tr, this message translates to:
  /// **'Hesabımı sil'**
  String get profileDelete;

  /// No description provided for @profileRetry.
  ///
  /// In tr, this message translates to:
  /// **'Tekrar dene'**
  String get profileRetry;

  /// No description provided for @profileStatGames.
  ///
  /// In tr, this message translates to:
  /// **'Oynanan oyun'**
  String get profileStatGames;

  /// No description provided for @profileStatAverage.
  ///
  /// In tr, this message translates to:
  /// **'Ortalama puan'**
  String get profileStatAverage;

  /// No description provided for @profileStatBest.
  ///
  /// In tr, this message translates to:
  /// **'En iyi oyun'**
  String get profileStatBest;

  /// No description provided for @profileStatStreak.
  ///
  /// In tr, this message translates to:
  /// **'Günlük seri'**
  String get profileStatStreak;

  /// No description provided for @profileStatStreakValue.
  ///
  /// In tr, this message translates to:
  /// **'{count, plural, =1{1 gün} other{{count} gün}}'**
  String profileStatStreakValue(int count);

  /// No description provided for @profileStatNone.
  ///
  /// In tr, this message translates to:
  /// **'–'**
  String get profileStatNone;

  /// No description provided for @profileEraTitle.
  ///
  /// In tr, this message translates to:
  /// **'Dönemlere göre başarın'**
  String get profileEraTitle;

  /// No description provided for @profileEraSubtitle.
  ///
  /// In tr, this message translates to:
  /// **'Kare başına ortalama, en çok 10.000'**
  String get profileEraSubtitle;

  /// No description provided for @profileEraNoData.
  ///
  /// In tr, this message translates to:
  /// **'–'**
  String get profileEraNoData;

  /// No description provided for @profileEraGeneric.
  ///
  /// In tr, this message translates to:
  /// **'Farklı dönemlerden oyunlar oynadıkça güçlü ve zayıf yönlerin burada görünür.'**
  String get profileEraGeneric;

  /// No description provided for @profileRecentTitle.
  ///
  /// In tr, this message translates to:
  /// **'Son oyunlar'**
  String get profileRecentTitle;

  /// No description provided for @profileRecentDaily.
  ///
  /// In tr, this message translates to:
  /// **'Günlük oyun'**
  String get profileRecentDaily;

  /// No description provided for @profileRecentFree.
  ///
  /// In tr, this message translates to:
  /// **'Serbest · {filters}'**
  String profileRecentFree(String filters);

  /// No description provided for @profileRecentFilters.
  ///
  /// In tr, this message translates to:
  /// **'{eras}, {region}'**
  String profileRecentFilters(String eras, String region);

  /// No description provided for @profileRecentOpen.
  ///
  /// In tr, this message translates to:
  /// **'Oyunun sonucunu aç'**
  String get profileRecentOpen;

  /// No description provided for @profileEmptyTitle.
  ///
  /// In tr, this message translates to:
  /// **'Henüz tamamlanmış oyunun yok'**
  String get profileEmptyTitle;

  /// No description provided for @profileEmptyBody.
  ///
  /// In tr, this message translates to:
  /// **'İlk oyununu bitirdiğinde istatistiklerin, günlük serin ve dönemlere göre başarın burada görünür.'**
  String get profileEmptyBody;

  /// No description provided for @profileEmptyPlay.
  ///
  /// In tr, this message translates to:
  /// **'Oyna'**
  String get profileEmptyPlay;

  /// No description provided for @profileDeleteTitle.
  ///
  /// In tr, this message translates to:
  /// **'Hesabını silmek üzeresin'**
  String get profileDeleteTitle;

  /// No description provided for @profileDeleteBody.
  ///
  /// In tr, this message translates to:
  /// **'Bu işlem geri alınamaz. Şunlar kalıcı olarak silinir:'**
  String get profileDeleteBody;

  /// No description provided for @profileDeleteItemProfile.
  ///
  /// In tr, this message translates to:
  /// **'Profilin ve görünen adın'**
  String get profileDeleteItemProfile;

  /// No description provided for @profileDeleteItemGames.
  ///
  /// In tr, this message translates to:
  /// **'Tüm oyunların, turların ve tahminlerin'**
  String get profileDeleteItemGames;

  /// No description provided for @profileDeleteItemSessions.
  ///
  /// In tr, this message translates to:
  /// **'Tüm cihazlardaki oturumların'**
  String get profileDeleteItemSessions;

  /// No description provided for @profileDeletePrompt.
  ///
  /// In tr, this message translates to:
  /// **'Onaylamak için aşağıya {word} yaz.'**
  String profileDeletePrompt(String word);

  /// No description provided for @profileDeleteWord.
  ///
  /// In tr, this message translates to:
  /// **'SİL'**
  String get profileDeleteWord;

  /// No description provided for @profileDeleteField.
  ///
  /// In tr, this message translates to:
  /// **'Onay kelimesi'**
  String get profileDeleteField;

  /// No description provided for @profileDeleteConfirm.
  ///
  /// In tr, this message translates to:
  /// **'Hesabı sil'**
  String get profileDeleteConfirm;

  /// No description provided for @profileDeleteCancel.
  ///
  /// In tr, this message translates to:
  /// **'Vazgeç'**
  String get profileDeleteCancel;

  /// No description provided for @profileDeleting.
  ///
  /// In tr, this message translates to:
  /// **'Siliniyor…'**
  String get profileDeleting;

  /// No description provided for @profileReauthPrompt.
  ///
  /// In tr, this message translates to:
  /// **'Güvenlik için tekrar giriş yap'**
  String get profileReauthPrompt;

  /// No description provided for @errorAdminRequired.
  ///
  /// In tr, this message translates to:
  /// **'Bu işlem için yönetici olmalısın.'**
  String get errorAdminRequired;

  /// No description provided for @errorMfaRequired.
  ///
  /// In tr, this message translates to:
  /// **'Yönetici paneli için iki adımlı doğrulama gerekiyor.'**
  String get errorMfaRequired;

  /// No description provided for @errorInvalidLimit.
  ///
  /// In tr, this message translates to:
  /// **'Sayfa boyutu geçersiz.'**
  String get errorInvalidLimit;

  /// No description provided for @errorInvalidOffset.
  ///
  /// In tr, this message translates to:
  /// **'Sayfa konumu geçersiz.'**
  String get errorInvalidOffset;

  /// No description provided for @errorInvalidFilter.
  ///
  /// In tr, this message translates to:
  /// **'Filtre geçersiz.'**
  String get errorInvalidFilter;

  /// No description provided for @errorInvalidQuery.
  ///
  /// In tr, this message translates to:
  /// **'Arama metni geçersiz (en fazla 100 karakter).'**
  String get errorInvalidQuery;

  /// No description provided for @adminImageErrorGeneric.
  ///
  /// In tr, this message translates to:
  /// **'Görsel kaydedilemedi.'**
  String get adminImageErrorGeneric;

  /// No description provided for @adminUploadErrorGeneric.
  ///
  /// In tr, this message translates to:
  /// **'Görsel yüklenemedi. Tekrar dene.'**
  String get adminUploadErrorGeneric;

  /// No description provided for @adminUploadErrorWebpUnsupported.
  ///
  /// In tr, this message translates to:
  /// **'Bu tarayıcı WebP üretemiyor. Görseli Chrome, Edge ya da Firefox ile yükle.'**
  String get adminUploadErrorWebpUnsupported;

  /// No description provided for @adminUploadErrorDecodeFailed.
  ///
  /// In tr, this message translates to:
  /// **'Dosya açılamadı. JPEG, PNG ya da WebP bir görsel seç.'**
  String get adminUploadErrorDecodeFailed;

  /// No description provided for @adminUploadErrorTooSmall.
  ///
  /// In tr, this message translates to:
  /// **'Görsel çok küçük: uzun kenarı en az 1000 piksel olmalı.'**
  String get adminUploadErrorTooSmall;

  /// No description provided for @adminUploadErrorInputTooLarge.
  ///
  /// In tr, this message translates to:
  /// **'Dosya çok büyük (en çok 50 MB ve 100 megapiksel).'**
  String get adminUploadErrorInputTooLarge;

  /// No description provided for @adminUploadErrorUnsupported.
  ///
  /// In tr, this message translates to:
  /// **'Görsel yükleme yalnızca tarayıcıda çalışır.'**
  String get adminUploadErrorUnsupported;

  /// No description provided for @adminUploadErrorInProgress.
  ///
  /// In tr, this message translates to:
  /// **'Bir yükleme zaten sürüyor.'**
  String get adminUploadErrorInProgress;

  /// No description provided for @adminUploadErrorNetwork.
  ///
  /// In tr, this message translates to:
  /// **'Bağlantı kurulamadı. İnternetini kontrol edip tekrar dene.'**
  String get adminUploadErrorNetwork;

  /// No description provided for @adminUploadErrorAdminRequired.
  ///
  /// In tr, this message translates to:
  /// **'Bu işlem için yönetici olarak giriş yapmalısın.'**
  String get adminUploadErrorAdminRequired;

  /// No description provided for @adminUploadErrorMfaRequired.
  ///
  /// In tr, this message translates to:
  /// **'Önce iki adımlı doğrulama kodunu gir.'**
  String get adminUploadErrorMfaRequired;

  /// No description provided for @adminUploadErrorTooManyUploads.
  ///
  /// In tr, this message translates to:
  /// **'Çok fazla açık yükleme var. Biraz bekle ya da tamamlanmamış yüklemeleri temizle.'**
  String get adminUploadErrorTooManyUploads;

  /// No description provided for @adminUploadErrorInvalidFile.
  ///
  /// In tr, this message translates to:
  /// **'Hazırlanan dosya doğrulamadan geçmedi. Başka bir görselle dene.'**
  String get adminUploadErrorInvalidFile;

  /// No description provided for @adminUploadErrorDuplicate.
  ///
  /// In tr, this message translates to:
  /// **'Bu görsel zaten havuzda var.'**
  String get adminUploadErrorDuplicate;

  /// No description provided for @adminUploadErrorExpired.
  ///
  /// In tr, this message translates to:
  /// **'Yükleme kaydı geçersiz ya da süresi dolmuş. Yeniden yükle.'**
  String get adminUploadErrorExpired;

  /// No description provided for @adminUploadErrorStorage.
  ///
  /// In tr, this message translates to:
  /// **'Dosya depoya yazılamadı. Biraz sonra tekrar dene.'**
  String get adminUploadErrorStorage;

  /// No description provided for @adminUploadErrorGateway.
  ///
  /// In tr, this message translates to:
  /// **'Oturum doğrulanamadı (401). Yeniden giriş yap; sürerse kurulum belgesindeki verify_jwt adımına bak.'**
  String get adminUploadErrorGateway;

  /// No description provided for @adminUploadErrorFunctionMissing.
  ///
  /// In tr, this message translates to:
  /// **'Yükleme servisi bulunamadı (admin-upload dağıtılmamış olabilir).'**
  String get adminUploadErrorFunctionMissing;

  /// No description provided for @adminImageErrorInvalidField.
  ///
  /// In tr, this message translates to:
  /// **'Formda tanınmayan bir alan var.'**
  String get adminImageErrorInvalidField;

  /// No description provided for @adminImageErrorRequiredFieldMissing.
  ///
  /// In tr, this message translates to:
  /// **'Tür, dönem, bölge, ülke ve iç başlık zorunlu.'**
  String get adminImageErrorRequiredFieldMissing;

  /// No description provided for @adminImageErrorInvalidCountry.
  ///
  /// In tr, this message translates to:
  /// **'Ülke kodu iki büyük harf olmalı (ör. TR).'**
  String get adminImageErrorInvalidCountry;

  /// No description provided for @adminImageErrorInvalidInternalTitle.
  ///
  /// In tr, this message translates to:
  /// **'İç başlık 1–200 karakter olmalı.'**
  String get adminImageErrorInvalidInternalTitle;

  /// No description provided for @adminImageErrorInvalidRadius.
  ///
  /// In tr, this message translates to:
  /// **'Kabul yarıçapı 0\'dan büyük, en fazla 5000 km olmalı.'**
  String get adminImageErrorInvalidRadius;

  /// No description provided for @adminImageErrorInvalidLocationLabel.
  ///
  /// In tr, this message translates to:
  /// **'Yer adı 1–200 karakter olmalı (TR ve EN).'**
  String get adminImageErrorInvalidLocationLabel;

  /// No description provided for @adminImageErrorInvalidResultTitle.
  ///
  /// In tr, this message translates to:
  /// **'Başlık 1–200 karakter olmalı (TR ve EN).'**
  String get adminImageErrorInvalidResultTitle;

  /// No description provided for @adminImageErrorInvalidUrl.
  ///
  /// In tr, this message translates to:
  /// **'Bağlantı http:// ya da https:// ile başlamalı, boşluk içermemeli.'**
  String get adminImageErrorInvalidUrl;

  /// No description provided for @adminImageErrorInvalidAuthor.
  ///
  /// In tr, this message translates to:
  /// **'Yazar 1–300 karakter olmalı.'**
  String get adminImageErrorInvalidAuthor;

  /// No description provided for @adminImageErrorInvalidLicense.
  ///
  /// In tr, this message translates to:
  /// **'Lisans izinli değil (Public Domain, CC0, CC BY x.y, CC BY-SA x.y; NC/ND olmaz).'**
  String get adminImageErrorInvalidLicense;

  /// No description provided for @adminImageErrorInvalidSourceName.
  ///
  /// In tr, this message translates to:
  /// **'Kaynak adı 1–200 karakter olmalı.'**
  String get adminImageErrorInvalidSourceName;

  /// No description provided for @adminImageErrorInvalidAiModel.
  ///
  /// In tr, this message translates to:
  /// **'AI modeli 1–100 karakter olmalı.'**
  String get adminImageErrorInvalidAiModel;

  /// No description provided for @adminImageErrorInvalidAiPrompt.
  ///
  /// In tr, this message translates to:
  /// **'AI promptu 1–4000 karakter olmalı.'**
  String get adminImageErrorInvalidAiPrompt;

  /// No description provided for @adminImageErrorInvalidAiDate.
  ///
  /// In tr, this message translates to:
  /// **'Üretim tarihi YYYY-AA-GG biçiminde, geçerli ve ileri tarihli olmayan bir gün olmalı.'**
  String get adminImageErrorInvalidAiDate;

  /// No description provided for @adminImageErrorInvalidStory.
  ///
  /// In tr, this message translates to:
  /// **'Hikâye 1–2000 karakter olmalı; İngilizce hikâye için Türkçesi de gerekir.'**
  String get adminImageErrorInvalidStory;

  /// No description provided for @adminImageErrorInvalidTags.
  ///
  /// In tr, this message translates to:
  /// **'Etiketler küçük harf, rakam ve _ (2–32 karakter), en fazla 10 ve tekrarsız olmalı.'**
  String get adminImageErrorInvalidTags;

  /// No description provided for @adminImageErrorInvalidHints.
  ///
  /// In tr, this message translates to:
  /// **'En fazla 3 ipucu; başlık 1–80, metin 1–500 karakter (TR ve EN).'**
  String get adminImageErrorInvalidHints;

  /// No description provided for @adminImageErrorInvalidAiChecks.
  ///
  /// In tr, this message translates to:
  /// **'AI kontrolleri yalnız AI görsellerde işaretlenebilir.'**
  String get adminImageErrorInvalidAiChecks;

  /// No description provided for @adminImageErrorKindMismatch.
  ///
  /// In tr, this message translates to:
  /// **'Gerçek fotoğrafta AI bilgileri (model, prompt, tarih) olamaz.'**
  String get adminImageErrorKindMismatch;

  /// No description provided for @adminImageErrorRegionCountryMismatch.
  ///
  /// In tr, this message translates to:
  /// **'Türkiye\'deki görselin bölgesi Türkiye olmalı.'**
  String get adminImageErrorRegionCountryMismatch;

  /// No description provided for @adminImageErrorAnswerIncomplete.
  ///
  /// In tr, this message translates to:
  /// **'Cevap eksik: yıl, konum, yarıçap, yer adları, başlıklar ve türe göre kaynak ya da AI bilgileri birlikte girilmeli.'**
  String get adminImageErrorAnswerIncomplete;

  /// No description provided for @adminImageErrorInvalidStatus.
  ///
  /// In tr, this message translates to:
  /// **'Geçersiz durum.'**
  String get adminImageErrorInvalidStatus;

  /// No description provided for @adminImageErrorInvalidUpload.
  ///
  /// In tr, this message translates to:
  /// **'Yüklenen dosyanın bilgileri geçersiz.'**
  String get adminImageErrorInvalidUpload;

  /// No description provided for @adminImageErrorImageNotFound.
  ///
  /// In tr, this message translates to:
  /// **'Görsel bulunamadı.'**
  String get adminImageErrorImageNotFound;

  /// No description provided for @adminImageErrorUploadInvalid.
  ///
  /// In tr, this message translates to:
  /// **'Yükleme kullanılamıyor (süresi dolmuş, zaten kullanılmış ya da tamamlanmamış). Dosyayı yeniden yükle.'**
  String get adminImageErrorUploadInvalid;

  /// No description provided for @adminImageErrorStaleImage.
  ///
  /// In tr, this message translates to:
  /// **'Görsel bu arada değişti. Sayfayı yenileyip yeniden dene.'**
  String get adminImageErrorStaleImage;

  /// No description provided for @adminImageErrorImageLocked.
  ///
  /// In tr, this message translates to:
  /// **'Yayındaki ya da oynanmış görselde tür, dönem, bölge, yıl, konum, yarıçap ve dosya değiştirilemez. Gerekirse arşivleyip yenisini ekle.'**
  String get adminImageErrorImageLocked;

  /// No description provided for @adminImageErrorImageInDaily.
  ///
  /// In tr, this message translates to:
  /// **'Bu görsel bugünkü ya da yaklaşan bir günlük meydan okumada; yayından alınamaz.'**
  String get adminImageErrorImageInDaily;

  /// No description provided for @adminImageErrorImageArchived.
  ///
  /// In tr, this message translates to:
  /// **'Arşivdeki görsel düzenlenemez ve yayınlanamaz; önce geri al.'**
  String get adminImageErrorImageArchived;

  /// No description provided for @adminImageErrorNotPublishable.
  ///
  /// In tr, this message translates to:
  /// **'Görsel yayın koşullarını sağlamıyor; yayın kontrolündeki eksikleri tamamla.'**
  String get adminImageErrorNotPublishable;

  /// No description provided for @adminImageErrorTooManyUploads.
  ///
  /// In tr, this message translates to:
  /// **'Çok fazla yükleme başlatıldı. Biraz bekleyip yeniden dene.'**
  String get adminImageErrorTooManyUploads;

  /// No description provided for @adminImageErrorDuplicateImage.
  ///
  /// In tr, this message translates to:
  /// **'Bu dosya zaten başka bir görselde kullanılıyor.'**
  String get adminImageErrorDuplicateImage;

  /// No description provided for @adminImageErrorConstraintViolation.
  ///
  /// In tr, this message translates to:
  /// **'Veritabanı kuralı kaydı reddetti (ör. görsel aynı anda günlük sete girdi). Sayfayı yenileyip yeniden dene.'**
  String get adminImageErrorConstraintViolation;

  /// No description provided for @adminPanelMenu.
  ///
  /// In tr, this message translates to:
  /// **'Yönetici paneli'**
  String get adminPanelMenu;

  /// No description provided for @adminBrandTag.
  ///
  /// In tr, this message translates to:
  /// **'Yönetici'**
  String get adminBrandTag;

  /// No description provided for @adminNavLabel.
  ///
  /// In tr, this message translates to:
  /// **'Yönetici menüsü'**
  String get adminNavLabel;

  /// No description provided for @adminNavImages.
  ///
  /// In tr, this message translates to:
  /// **'Görseller'**
  String get adminNavImages;

  /// No description provided for @adminNavDaily.
  ///
  /// In tr, this message translates to:
  /// **'Günlük takvim'**
  String get adminNavDaily;

  /// No description provided for @adminNavReports.
  ///
  /// In tr, this message translates to:
  /// **'Bildirilen hatalar'**
  String get adminNavReports;

  /// No description provided for @adminNavStats.
  ///
  /// In tr, this message translates to:
  /// **'Oyun istatistikleri'**
  String get adminNavStats;

  /// No description provided for @adminNavScoring.
  ///
  /// In tr, this message translates to:
  /// **'Puanlama ayarları'**
  String get adminNavScoring;

  /// No description provided for @adminComingSoon.
  ///
  /// In tr, this message translates to:
  /// **'Yakında'**
  String get adminComingSoon;

  /// No description provided for @adminBackToGame.
  ///
  /// In tr, this message translates to:
  /// **'Oyuna dön'**
  String get adminBackToGame;

  /// No description provided for @adminImagesTitle.
  ///
  /// In tr, this message translates to:
  /// **'Görsel havuzu'**
  String get adminImagesTitle;

  /// No description provided for @adminNewImage.
  ///
  /// In tr, this message translates to:
  /// **'Yeni görsel'**
  String get adminNewImage;

  /// No description provided for @adminTotalCount.
  ///
  /// In tr, this message translates to:
  /// **'Toplam {count} kayıt'**
  String adminTotalCount(int count);

  /// No description provided for @adminColImage.
  ///
  /// In tr, this message translates to:
  /// **'Görsel'**
  String get adminColImage;

  /// No description provided for @adminColKind.
  ///
  /// In tr, this message translates to:
  /// **'Tür'**
  String get adminColKind;

  /// No description provided for @adminColStatus.
  ///
  /// In tr, this message translates to:
  /// **'Durum'**
  String get adminColStatus;

  /// No description provided for @adminColYears.
  ///
  /// In tr, this message translates to:
  /// **'Yıl aralığı'**
  String get adminColYears;

  /// No description provided for @adminStatusDraft.
  ///
  /// In tr, this message translates to:
  /// **'Taslak'**
  String get adminStatusDraft;

  /// No description provided for @adminStatusReview.
  ///
  /// In tr, this message translates to:
  /// **'Kontrolde'**
  String get adminStatusReview;

  /// No description provided for @adminStatusPublished.
  ///
  /// In tr, this message translates to:
  /// **'Yayında'**
  String get adminStatusPublished;

  /// No description provided for @adminNoAnswer.
  ///
  /// In tr, this message translates to:
  /// **'Cevap yok'**
  String get adminNoAnswer;

  /// No description provided for @adminImagesEmpty.
  ///
  /// In tr, this message translates to:
  /// **'Bu filtrelerle görsel yok.'**
  String get adminImagesEmpty;

  /// No description provided for @adminPagePrev.
  ///
  /// In tr, this message translates to:
  /// **'Önceki'**
  String get adminPagePrev;

  /// No description provided for @adminPageNext.
  ///
  /// In tr, this message translates to:
  /// **'Sonraki'**
  String get adminPageNext;

  /// No description provided for @adminPageRange.
  ///
  /// In tr, this message translates to:
  /// **'{from}–{to} / {total}'**
  String adminPageRange(int from, int to, int total);

  /// No description provided for @adminStatPublished.
  ///
  /// In tr, this message translates to:
  /// **'Yayında / hedef'**
  String get adminStatPublished;

  /// No description provided for @adminStatReview.
  ///
  /// In tr, this message translates to:
  /// **'Kontrolde'**
  String get adminStatReview;

  /// No description provided for @adminStatDraft.
  ///
  /// In tr, this message translates to:
  /// **'Taslak'**
  String get adminStatDraft;

  /// No description provided for @adminStatDaily.
  ///
  /// In tr, this message translates to:
  /// **'Günlük takvim dolu'**
  String get adminStatDaily;

  /// No description provided for @adminStatDays.
  ///
  /// In tr, this message translates to:
  /// **'{count} gün'**
  String adminStatDays(int count);

  /// No description provided for @adminSearchHint.
  ///
  /// In tr, this message translates to:
  /// **'Başlık, ID veya yer ara'**
  String get adminSearchHint;

  /// No description provided for @adminSearchLabel.
  ///
  /// In tr, this message translates to:
  /// **'Görsel ara'**
  String get adminSearchLabel;

  /// No description provided for @adminFilterAllStatuses.
  ///
  /// In tr, this message translates to:
  /// **'Tüm durumlar'**
  String get adminFilterAllStatuses;

  /// No description provided for @adminFilterAllKinds.
  ///
  /// In tr, this message translates to:
  /// **'Tüm türler'**
  String get adminFilterAllKinds;

  /// No description provided for @adminFilterStatusGroup.
  ///
  /// In tr, this message translates to:
  /// **'Duruma göre filtrele'**
  String get adminFilterStatusGroup;

  /// No description provided for @adminFilterKindGroup.
  ///
  /// In tr, this message translates to:
  /// **'Türe göre filtrele'**
  String get adminFilterKindGroup;

  /// No description provided for @adminKindReal.
  ///
  /// In tr, this message translates to:
  /// **'Gerçek'**
  String get adminKindReal;

  /// No description provided for @adminKindAi.
  ///
  /// In tr, this message translates to:
  /// **'AI'**
  String get adminKindAi;

  /// No description provided for @adminColCountry.
  ///
  /// In tr, this message translates to:
  /// **'Ülke'**
  String get adminColCountry;

  /// No description provided for @adminColEra.
  ///
  /// In tr, this message translates to:
  /// **'Dönem'**
  String get adminColEra;

  /// No description provided for @adminColLicense.
  ///
  /// In tr, this message translates to:
  /// **'Lisans'**
  String get adminColLicense;

  /// No description provided for @adminEdit.
  ///
  /// In tr, this message translates to:
  /// **'Düzenle'**
  String get adminEdit;

  /// No description provided for @adminRetry.
  ///
  /// In tr, this message translates to:
  /// **'Tekrar dene'**
  String get adminRetry;

  /// No description provided for @adminMfaPreparing.
  ///
  /// In tr, this message translates to:
  /// **'Hazırlanıyor…'**
  String get adminMfaPreparing;

  /// No description provided for @adminMfaEnrollTitle.
  ///
  /// In tr, this message translates to:
  /// **'İki adımlı doğrulamayı kur'**
  String get adminMfaEnrollTitle;

  /// No description provided for @adminMfaEnrollBody.
  ///
  /// In tr, this message translates to:
  /// **'Authenticator uygulamanla QR kodu tara, uygulamadaki 6 haneli kodu aşağıya yaz. QR kodu okuyamazsan gizli anahtarı uygulamaya elle gir.'**
  String get adminMfaEnrollBody;

  /// No description provided for @adminMfaQrSemantic.
  ///
  /// In tr, this message translates to:
  /// **'Authenticator uygulaması için QR kodu'**
  String get adminMfaQrSemantic;

  /// No description provided for @adminMfaSecretLabel.
  ///
  /// In tr, this message translates to:
  /// **'Gizli anahtar'**
  String get adminMfaSecretLabel;

  /// No description provided for @adminMfaCopy.
  ///
  /// In tr, this message translates to:
  /// **'Anahtarı kopyala'**
  String get adminMfaCopy;

  /// No description provided for @adminMfaCopied.
  ///
  /// In tr, this message translates to:
  /// **'Anahtar kopyalandı'**
  String get adminMfaCopied;

  /// No description provided for @adminMfaVerifyTitle.
  ///
  /// In tr, this message translates to:
  /// **'Doğrulama kodu'**
  String get adminMfaVerifyTitle;

  /// No description provided for @adminMfaVerifyBody.
  ///
  /// In tr, this message translates to:
  /// **'Yönetici paneli için Authenticator uygulamandaki 6 haneli kodu yaz.'**
  String get adminMfaVerifyBody;

  /// No description provided for @adminMfaCodeLabel.
  ///
  /// In tr, this message translates to:
  /// **'6 haneli kod'**
  String get adminMfaCodeLabel;

  /// No description provided for @adminMfaSubmit.
  ///
  /// In tr, this message translates to:
  /// **'Doğrula'**
  String get adminMfaSubmit;

  /// No description provided for @adminMfaChecking.
  ///
  /// In tr, this message translates to:
  /// **'Doğrulanıyor…'**
  String get adminMfaChecking;

  /// No description provided for @adminMfaErrorInvalid.
  ///
  /// In tr, this message translates to:
  /// **'Kod yanlış ya da süresi geçti. Uygulamadaki güncel kodu dene.'**
  String get adminMfaErrorInvalid;

  /// No description provided for @adminMfaErrorRate.
  ///
  /// In tr, this message translates to:
  /// **'Çok fazla deneme yapıldı. Biraz bekleyip tekrar dene.'**
  String get adminMfaErrorRate;

  /// No description provided for @adminMfaErrorExpired.
  ///
  /// In tr, this message translates to:
  /// **'Doğrulama süresi doldu. Tekrar dene.'**
  String get adminMfaErrorExpired;

  /// No description provided for @adminMfaErrorNetwork.
  ///
  /// In tr, this message translates to:
  /// **'Bağlantı kurulamadı. İnternetini kontrol edip tekrar dene.'**
  String get adminMfaErrorNetwork;

  /// No description provided for @adminMfaErrorUnknown.
  ///
  /// In tr, this message translates to:
  /// **'Doğrulama tamamlanamadı. Biraz sonra tekrar dene.'**
  String get adminMfaErrorUnknown;

  /// No description provided for @adminMfaSetupFailed.
  ///
  /// In tr, this message translates to:
  /// **'Kurulum başlatılamadı.'**
  String get adminMfaSetupFailed;

  /// No description provided for @adminMfaLocked.
  ///
  /// In tr, this message translates to:
  /// **'{seconds} sn sonra tekrar deneyebilirsin'**
  String adminMfaLocked(int seconds);

  /// No description provided for @guessMobileTabWhen.
  ///
  /// In tr, this message translates to:
  /// **'Ne zaman?'**
  String get guessMobileTabWhen;

  /// No description provided for @guessMobileTabWhere.
  ///
  /// In tr, this message translates to:
  /// **'Nerede?'**
  String get guessMobileTabWhere;

  /// No description provided for @guessMobileTabsSemantic.
  ///
  /// In tr, this message translates to:
  /// **'Tahmin sekmeleri'**
  String get guessMobileTabsSemantic;

  /// No description provided for @guessMobileTabWherePlaceholder.
  ///
  /// In tr, this message translates to:
  /// **'İğne bırak'**
  String get guessMobileTabWherePlaceholder;

  /// No description provided for @guessMobileMapHint.
  ///
  /// In tr, this message translates to:
  /// **'İki parmakla yakınlaştır, dokunarak iğne bırak'**
  String get guessMobileMapHint;

  /// No description provided for @guessMobileMapHintWithPin.
  ///
  /// In tr, this message translates to:
  /// **'İki parmakla yakınlaştır, dokunarak iğne bırak · {coords}'**
  String guessMobileMapHintWithPin(String coords);

  /// No description provided for @guessMobileHintsButton.
  ///
  /// In tr, this message translates to:
  /// **'İpuçları'**
  String get guessMobileHintsButton;

  /// No description provided for @guessMobileHintsButtonCount.
  ///
  /// In tr, this message translates to:
  /// **'İpuçları, {count} ipucu açık'**
  String guessMobileHintsButtonCount(int count);

  /// No description provided for @guessHintsSheetTitle.
  ///
  /// In tr, this message translates to:
  /// **'İpuçları'**
  String get guessHintsSheetTitle;

  /// No description provided for @guessHintsSheetEmpty.
  ///
  /// In tr, this message translates to:
  /// **'Henüz ipucu açmadın. Her ipucu {points} puana mal olur.'**
  String guessHintsSheetEmpty(String points);

  /// No description provided for @guessHintsSheetNone.
  ///
  /// In tr, this message translates to:
  /// **'Bu turda ipucu açmadın.'**
  String get guessHintsSheetNone;

  /// No description provided for @guessHintsSheetNext.
  ///
  /// In tr, this message translates to:
  /// **'Sonraki ipucunu aç'**
  String get guessHintsSheetNext;

  /// No description provided for @guessHintsSheetNextCost.
  ///
  /// In tr, this message translates to:
  /// **'−{points} puan'**
  String guessHintsSheetNextCost(String points);

  /// No description provided for @guessHintsSheetClose.
  ///
  /// In tr, this message translates to:
  /// **'İpuçlarını kapat'**
  String get guessHintsSheetClose;

  /// No description provided for @guessMobileTimeLabel.
  ///
  /// In tr, this message translates to:
  /// **'Zaman'**
  String get guessMobileTimeLabel;

  /// No description provided for @guessMobilePlaceLabel.
  ///
  /// In tr, this message translates to:
  /// **'Yer'**
  String get guessMobilePlaceLabel;

  /// No description provided for @guessMobilePlaceLabelKm.
  ///
  /// In tr, this message translates to:
  /// **'Yer · {km} km'**
  String guessMobilePlaceLabelKm(String km);

  /// No description provided for @guessMobileYearsOff.
  ///
  /// In tr, this message translates to:
  /// **'{count, plural, =1{1 yıl fark} other{{count} yıl fark}}'**
  String guessMobileYearsOff(int count);

  /// No description provided for @guessMobileYearExact.
  ///
  /// In tr, this message translates to:
  /// **'Tam isabet'**
  String get guessMobileYearExact;

  /// No description provided for @guessMobileYearInRange.
  ///
  /// In tr, this message translates to:
  /// **'Aralıkta'**
  String get guessMobileYearInRange;

  /// No description provided for @guessMobileKm.
  ///
  /// In tr, this message translates to:
  /// **'{km} km'**
  String guessMobileKm(String km);

  /// No description provided for @guessMobileHintPenaltyLabel.
  ///
  /// In tr, this message translates to:
  /// **'İpucu'**
  String get guessMobileHintPenaltyLabel;

  /// No description provided for @adminFormTitleNew.
  ///
  /// In tr, this message translates to:
  /// **'Yeni görsel'**
  String get adminFormTitleNew;

  /// No description provided for @adminFormBreadcrumbLabel.
  ///
  /// In tr, this message translates to:
  /// **'Sayfa yolu'**
  String get adminFormBreadcrumbLabel;

  /// No description provided for @adminFormSaveDraft.
  ///
  /// In tr, this message translates to:
  /// **'Taslak olarak kaydet'**
  String get adminFormSaveDraft;

  /// No description provided for @adminFormSaving.
  ///
  /// In tr, this message translates to:
  /// **'Kaydediliyor…'**
  String get adminFormSaving;

  /// No description provided for @adminFormToReview.
  ///
  /// In tr, this message translates to:
  /// **'Kontrole gönder'**
  String get adminFormToReview;

  /// No description provided for @adminFormPublish.
  ///
  /// In tr, this message translates to:
  /// **'Yayınla'**
  String get adminFormPublish;

  /// No description provided for @adminFormSavedNotice.
  ///
  /// In tr, this message translates to:
  /// **'Taslak kaydedildi.'**
  String get adminFormSavedNotice;

  /// No description provided for @adminFormSectionBasics.
  ///
  /// In tr, this message translates to:
  /// **'Temel bilgiler'**
  String get adminFormSectionBasics;

  /// No description provided for @adminFormSectionTime.
  ///
  /// In tr, this message translates to:
  /// **'Zaman'**
  String get adminFormSectionTime;

  /// No description provided for @adminFormSectionSource.
  ///
  /// In tr, this message translates to:
  /// **'Kaynak ve lisans'**
  String get adminFormSectionSource;

  /// No description provided for @adminFormTimeDescription.
  ///
  /// In tr, this message translates to:
  /// **'MÖ yıllar astronomik sayıyla girilir: MÖ 1 = 0, MÖ 500 = −499.'**
  String get adminFormTimeDescription;

  /// No description provided for @adminFormFieldTitle.
  ///
  /// In tr, this message translates to:
  /// **'Başlık'**
  String get adminFormFieldTitle;

  /// No description provided for @adminFormFieldTitleHelp.
  ///
  /// In tr, this message translates to:
  /// **'Oyuncu görmez'**
  String get adminFormFieldTitleHelp;

  /// No description provided for @adminFormFieldKind.
  ///
  /// In tr, this message translates to:
  /// **'Görsel türü'**
  String get adminFormFieldKind;

  /// No description provided for @adminFormKindReal.
  ///
  /// In tr, this message translates to:
  /// **'Gerçek fotoğraf'**
  String get adminFormKindReal;

  /// No description provided for @adminFormKindAi.
  ///
  /// In tr, this message translates to:
  /// **'AI canlandırma'**
  String get adminFormKindAi;

  /// No description provided for @adminFormFieldEra.
  ///
  /// In tr, this message translates to:
  /// **'Dönem'**
  String get adminFormFieldEra;

  /// No description provided for @adminFormFieldRegion.
  ///
  /// In tr, this message translates to:
  /// **'Bölge'**
  String get adminFormFieldRegion;

  /// No description provided for @adminFormFieldCountry.
  ///
  /// In tr, this message translates to:
  /// **'Ülke'**
  String get adminFormFieldCountry;

  /// No description provided for @adminFormFieldCountryHelp.
  ///
  /// In tr, this message translates to:
  /// **'İki harfli ülke kodu, ör. TR'**
  String get adminFormFieldCountryHelp;

  /// No description provided for @adminFormSelectHint.
  ///
  /// In tr, this message translates to:
  /// **'Seç…'**
  String get adminFormSelectHint;

  /// No description provided for @adminFormFieldYearMin.
  ///
  /// In tr, this message translates to:
  /// **'En erken yıl'**
  String get adminFormFieldYearMin;

  /// No description provided for @adminFormFieldYearMax.
  ///
  /// In tr, this message translates to:
  /// **'En geç yıl'**
  String get adminFormFieldYearMax;

  /// No description provided for @adminFormFieldSourceUrl.
  ///
  /// In tr, this message translates to:
  /// **'Kaynak bağlantısı'**
  String get adminFormFieldSourceUrl;

  /// No description provided for @adminFormFieldSourceName.
  ///
  /// In tr, this message translates to:
  /// **'Kaynak adı'**
  String get adminFormFieldSourceName;

  /// No description provided for @adminFormFieldAuthor.
  ///
  /// In tr, this message translates to:
  /// **'Eser sahibi'**
  String get adminFormFieldAuthor;

  /// No description provided for @adminFormFieldLicense.
  ///
  /// In tr, this message translates to:
  /// **'Lisans'**
  String get adminFormFieldLicense;

  /// No description provided for @adminFormLicenseOther.
  ///
  /// In tr, this message translates to:
  /// **'Diğer…'**
  String get adminFormLicenseOther;

  /// No description provided for @adminFormFieldLicenseOther.
  ///
  /// In tr, this message translates to:
  /// **'Lisans adı'**
  String get adminFormFieldLicenseOther;

  /// No description provided for @adminFormPreviewLabel.
  ///
  /// In tr, this message translates to:
  /// **'Görsel önizlemesi'**
  String get adminFormPreviewLabel;

  /// No description provided for @adminFormEmptyImage.
  ///
  /// In tr, this message translates to:
  /// **'Henüz görsel seçilmedi'**
  String get adminFormEmptyImage;

  /// No description provided for @adminFormPickImage.
  ///
  /// In tr, this message translates to:
  /// **'Görsel seç'**
  String get adminFormPickImage;

  /// No description provided for @adminFormChangeImage.
  ///
  /// In tr, this message translates to:
  /// **'Görseli değiştir'**
  String get adminFormChangeImage;

  /// No description provided for @adminFormPreparing.
  ///
  /// In tr, this message translates to:
  /// **'Hazırlanıyor ve yükleniyor…'**
  String get adminFormPreparing;

  /// No description provided for @adminFormChecksTitle.
  ///
  /// In tr, this message translates to:
  /// **'Dosya kontrolleri'**
  String get adminFormChecksTitle;

  /// No description provided for @adminFormChecksEmpty.
  ///
  /// In tr, this message translates to:
  /// **'Görsel seçilince burada görünür.'**
  String get adminFormChecksEmpty;

  /// No description provided for @adminFormCheckPassed.
  ///
  /// In tr, this message translates to:
  /// **'Geçti'**
  String get adminFormCheckPassed;

  /// No description provided for @adminFormCheckFailed.
  ///
  /// In tr, this message translates to:
  /// **'Geçmedi'**
  String get adminFormCheckFailed;

  /// No description provided for @adminFormCheckSize.
  ///
  /// In tr, this message translates to:
  /// **'Boyut: {width} × {height} px'**
  String adminFormCheckSize(int width, int height);

  /// No description provided for @adminFormCheckFormat.
  ///
  /// In tr, this message translates to:
  /// **'WebP; EXIF, konum ve renk profili temizlendi'**
  String get adminFormCheckFormat;

  /// No description provided for @adminFormCheckThumb.
  ///
  /// In tr, this message translates to:
  /// **'Küçük görsel (480 px) hazır'**
  String get adminFormCheckThumb;

  /// No description provided for @adminFormCheckBytes.
  ///
  /// In tr, this message translates to:
  /// **'Dosya boyutu: tam {full}, küçük {thumb}'**
  String adminFormCheckBytes(String full, String thumb);

  /// No description provided for @adminFormCheckDraftMin.
  ///
  /// In tr, this message translates to:
  /// **'Taslak için uzun kenar en az 1000 px'**
  String get adminFormCheckDraftMin;

  /// No description provided for @adminFormCheckPublishMin.
  ///
  /// In tr, this message translates to:
  /// **'Yayın için uzun kenar en az 1600 px'**
  String get adminFormCheckPublishMin;

  /// No description provided for @adminFormCoreLocked.
  ///
  /// In tr, this message translates to:
  /// **'Değiştirmek için arşivle ve yenisini ekle.'**
  String get adminFormCoreLocked;

  /// No description provided for @adminFormReload.
  ///
  /// In tr, this message translates to:
  /// **'Yeniden yükle'**
  String get adminFormReload;

  /// No description provided for @adminFormUnsavedTitle.
  ///
  /// In tr, this message translates to:
  /// **'Kaydedilmemiş değişiklikler var'**
  String get adminFormUnsavedTitle;

  /// No description provided for @adminFormUnsavedBody.
  ///
  /// In tr, this message translates to:
  /// **'Sayfadan çıkarsan yaptığın değişiklikler kaybolur.'**
  String get adminFormUnsavedBody;

  /// No description provided for @adminFormLeave.
  ///
  /// In tr, this message translates to:
  /// **'Kaydetmeden çık'**
  String get adminFormLeave;

  /// No description provided for @adminFormStay.
  ///
  /// In tr, this message translates to:
  /// **'Sayfada kal'**
  String get adminFormStay;

  /// No description provided for @adminStatusArchived.
  ///
  /// In tr, this message translates to:
  /// **'Arşivde'**
  String get adminStatusArchived;

  /// No description provided for @adminFormToDraft.
  ///
  /// In tr, this message translates to:
  /// **'Taslağa al'**
  String get adminFormToDraft;

  /// No description provided for @adminFormArchive.
  ///
  /// In tr, this message translates to:
  /// **'Arşivle'**
  String get adminFormArchive;

  /// No description provided for @adminFormRestore.
  ///
  /// In tr, this message translates to:
  /// **'Taslağa al (geri yükle)'**
  String get adminFormRestore;

  /// No description provided for @adminFormPublishCheckTitle.
  ///
  /// In tr, this message translates to:
  /// **'Yayın kontrolü'**
  String get adminFormPublishCheckTitle;

  /// No description provided for @adminFormPublishCheckStale.
  ///
  /// In tr, this message translates to:
  /// **'Kaydedilmiş hâle göre; kaydedilmemiş değişiklikler sayılmaz.'**
  String get adminFormPublishCheckStale;

  /// No description provided for @adminPublishProblemArchived.
  ///
  /// In tr, this message translates to:
  /// **'Görsel arşivde değil'**
  String get adminPublishProblemArchived;

  /// No description provided for @adminPublishProblemAnswer.
  ///
  /// In tr, this message translates to:
  /// **'Cevap (yıl, konum, kaynak) kaydedilmiş'**
  String get adminPublishProblemAnswer;

  /// No description provided for @adminPublishProblemHints.
  ///
  /// In tr, this message translates to:
  /// **'Tam 3 ipucu kartı kaydedilmiş'**
  String get adminPublishProblemHints;

  /// No description provided for @adminPublishProblemStory.
  ///
  /// In tr, this message translates to:
  /// **'Türkçe hikâye yazılmış'**
  String get adminPublishProblemStory;

  /// No description provided for @adminPublishProblemResolution.
  ///
  /// In tr, this message translates to:
  /// **'Uzun kenar en az 1600 px'**
  String get adminPublishProblemResolution;

  /// No description provided for @adminPublishProblemLicense.
  ///
  /// In tr, this message translates to:
  /// **'Lisans izin verilenlerden (Public Domain, CC0, CC BY, CC BY-SA)'**
  String get adminPublishProblemLicense;

  /// No description provided for @adminPublishProblemAiChecks.
  ///
  /// In tr, this message translates to:
  /// **'Üç tarihsel kontrol işaretli (AI)'**
  String get adminPublishProblemAiChecks;

  /// No description provided for @adminPublishProblemArchivedBad.
  ///
  /// In tr, this message translates to:
  /// **'Görsel arşivde; önce taslağa al'**
  String get adminPublishProblemArchivedBad;

  /// No description provided for @adminPublishProblemAnswerBad.
  ///
  /// In tr, this message translates to:
  /// **'Cevap eksik: kaydedilmiş bir cevap yok'**
  String get adminPublishProblemAnswerBad;

  /// No description provided for @adminPublishProblemHintsBad.
  ///
  /// In tr, this message translates to:
  /// **'Tam 3 ipucu kartı gerekli'**
  String get adminPublishProblemHintsBad;

  /// No description provided for @adminPublishProblemStoryBad.
  ///
  /// In tr, this message translates to:
  /// **'Türkçe hikâye eksik'**
  String get adminPublishProblemStoryBad;

  /// No description provided for @adminPublishProblemResolutionBad.
  ///
  /// In tr, this message translates to:
  /// **'Çözünürlük düşük: uzun kenar 1600 px\'ten az'**
  String get adminPublishProblemResolutionBad;

  /// No description provided for @adminPublishProblemLicenseBad.
  ///
  /// In tr, this message translates to:
  /// **'Lisans izin verilen listede değil'**
  String get adminPublishProblemLicenseBad;

  /// No description provided for @adminPublishProblemAiChecksBad.
  ///
  /// In tr, this message translates to:
  /// **'Tarihsel kontrollerin üçü de işaretlenmeli'**
  String get adminPublishProblemAiChecksBad;

  /// No description provided for @adminFormPublishBlockedNote.
  ///
  /// In tr, this message translates to:
  /// **'Yayınlamak için: {reasons}'**
  String adminFormPublishBlockedNote(Object reasons);

  /// No description provided for @adminFormPublishBlockedDirty.
  ///
  /// In tr, this message translates to:
  /// **'Yayınlamadan önce değişiklikleri taslak olarak kaydet.'**
  String get adminFormPublishBlockedDirty;

  /// No description provided for @adminFormPublishBlockedDaily.
  ///
  /// In tr, this message translates to:
  /// **'Bugünkü ya da gelecek bir günlükte; yayından alınamaz.'**
  String get adminFormPublishBlockedDaily;

  /// No description provided for @adminFormSaveFirstTitle.
  ///
  /// In tr, this message translates to:
  /// **'Önce kaydet'**
  String get adminFormSaveFirstTitle;

  /// No description provided for @adminFormSaveFirstBody.
  ///
  /// In tr, this message translates to:
  /// **'Kaydedilmemiş değişiklikler var. \"Taslak olarak kaydet\"e bas, sonra durumu değiştir.'**
  String get adminFormSaveFirstBody;

  /// No description provided for @adminFormOk.
  ///
  /// In tr, this message translates to:
  /// **'Tamam'**
  String get adminFormOk;

  /// No description provided for @adminFormCancel.
  ///
  /// In tr, this message translates to:
  /// **'Vazgeç'**
  String get adminFormCancel;

  /// No description provided for @adminFormArchiveConfirmTitle.
  ///
  /// In tr, this message translates to:
  /// **'Görsel arşivlensin mi?'**
  String get adminFormArchiveConfirmTitle;

  /// No description provided for @adminFormArchiveConfirmBody.
  ///
  /// In tr, this message translates to:
  /// **'Arşivlenen görsel oyundan kalkar, düzenlenemez ve yayınlanamaz. \"Taslağa al\" ile geri alabilirsin.'**
  String get adminFormArchiveConfirmBody;

  /// No description provided for @adminFormArchiveConfirmBodyPublished.
  ///
  /// In tr, this message translates to:
  /// **'Bu görsel şu an yayında; arşivlenince oyundan kalkar ve oyunculara gösterilmez. Düzenlenemez; \"Taslağa al\" ile geri alabilirsin.'**
  String get adminFormArchiveConfirmBodyPublished;

  /// No description provided for @adminFormToDraftConfirmTitle.
  ///
  /// In tr, this message translates to:
  /// **'Görsel yayından alınsın mı?'**
  String get adminFormToDraftConfirmTitle;

  /// No description provided for @adminFormToDraftConfirmBody.
  ///
  /// In tr, this message translates to:
  /// **'Bu görsel şu an yayında; taslağa alınca oyundan kalkar ve oyunculara gösterilmez. Yeniden yayınlamak için yayın şartları tekrar denetlenir.'**
  String get adminFormToDraftConfirmBody;

  /// No description provided for @adminFormArchivedNotice.
  ///
  /// In tr, this message translates to:
  /// **'Bu görsel arşivde: düzenlenemez ve oyunda çıkmaz. Düzenlemek için önce \"Taslağa al (geri yükle)\".'**
  String get adminFormArchivedNotice;

  /// No description provided for @adminFormConflictNotice.
  ///
  /// In tr, this message translates to:
  /// **'Bu görsel sen düzenlerken başka yerde değişti. Kaydedilmemiş değişiklikler uygulanamaz.'**
  String get adminFormConflictNotice;

  /// No description provided for @adminFormReloadConfirmTitle.
  ///
  /// In tr, this message translates to:
  /// **'Yeniden yüklensin mi?'**
  String get adminFormReloadConfirmTitle;

  /// No description provided for @adminFormReloadConfirmBody.
  ///
  /// In tr, this message translates to:
  /// **'Yeniden yüklersen kaydedilmemiş değişikliklerin kaybolur.'**
  String get adminFormReloadConfirmBody;

  /// No description provided for @adminFormReloadConfirm.
  ///
  /// In tr, this message translates to:
  /// **'Yeniden yükle ve değişiklikleri at'**
  String get adminFormReloadConfirm;

  /// No description provided for @adminFormStatusChanged.
  ///
  /// In tr, this message translates to:
  /// **'Durum güncellendi.'**
  String get adminFormStatusChanged;

  /// No description provided for @adminFormStatusChanging.
  ///
  /// In tr, this message translates to:
  /// **'Güncelleniyor…'**
  String get adminFormStatusChanging;

  /// No description provided for @adminFormCheckRatio.
  ///
  /// In tr, this message translates to:
  /// **'Oyunda 3:2 çerçeveye kırpılır: görselin yaklaşık %{percent} kadarı görünür'**
  String adminFormCheckRatio(int percent);

  /// No description provided for @adminFormCheckRatioOk.
  ///
  /// In tr, this message translates to:
  /// **'Oran oyun çerçevesine (3:2) uygun'**
  String get adminFormCheckRatioOk;

  /// No description provided for @adminFormIssueTitleRequired.
  ///
  /// In tr, this message translates to:
  /// **'Başlık boş olamaz.'**
  String get adminFormIssueTitleRequired;

  /// No description provided for @adminFormIssueTitleTooLong.
  ///
  /// In tr, this message translates to:
  /// **'Başlık en çok 200 karakter olabilir.'**
  String get adminFormIssueTitleTooLong;

  /// No description provided for @adminFormIssueEraRequired.
  ///
  /// In tr, this message translates to:
  /// **'Bir dönem seç.'**
  String get adminFormIssueEraRequired;

  /// No description provided for @adminFormIssueRegionRequired.
  ///
  /// In tr, this message translates to:
  /// **'Bir bölge seç.'**
  String get adminFormIssueRegionRequired;

  /// No description provided for @adminFormIssueCountryFormat.
  ///
  /// In tr, this message translates to:
  /// **'İki büyük harf yaz, ör. TR.'**
  String get adminFormIssueCountryFormat;

  /// No description provided for @adminFormIssueCountryRegion.
  ///
  /// In tr, this message translates to:
  /// **'TR görselleri Türkiye bölgesinde olmalı.'**
  String get adminFormIssueCountryRegion;

  /// No description provided for @adminFormIssueYearNotNumber.
  ///
  /// In tr, this message translates to:
  /// **'Yıl tam sayı olmalı (MÖ için eksi işareti).'**
  String get adminFormIssueYearNotNumber;

  /// No description provided for @adminFormIssueYearRange.
  ///
  /// In tr, this message translates to:
  /// **'Yıl −9999 ile 2100 arasında olmalı.'**
  String get adminFormIssueYearRange;

  /// No description provided for @adminFormIssueYearOrder.
  ///
  /// In tr, this message translates to:
  /// **'En erken yıl, en geç yıldan büyük olamaz.'**
  String get adminFormIssueYearOrder;

  /// No description provided for @adminFormIssueUrlFormat.
  ///
  /// In tr, this message translates to:
  /// **'http:// ya da https:// ile başlayan bir adres yaz.'**
  String get adminFormIssueUrlFormat;

  /// No description provided for @adminFormIssueTooLong.
  ///
  /// In tr, this message translates to:
  /// **'Metin çok uzun.'**
  String get adminFormIssueTooLong;

  /// No description provided for @adminFormSectionLocation.
  ///
  /// In tr, this message translates to:
  /// **'Konum'**
  String get adminFormSectionLocation;

  /// No description provided for @adminFormLocationDescription.
  ///
  /// In tr, this message translates to:
  /// **'Haritaya tıkla ya da enlem ve boylamı yaz'**
  String get adminFormLocationDescription;

  /// No description provided for @adminFormMapLabel.
  ///
  /// In tr, this message translates to:
  /// **'Cevap konumu haritası'**
  String get adminFormMapLabel;

  /// No description provided for @adminFormFieldLat.
  ///
  /// In tr, this message translates to:
  /// **'Enlem'**
  String get adminFormFieldLat;

  /// No description provided for @adminFormFieldLng.
  ///
  /// In tr, this message translates to:
  /// **'Boylam'**
  String get adminFormFieldLng;

  /// No description provided for @adminFormFieldRadius.
  ///
  /// In tr, this message translates to:
  /// **'Kabul yarıçapı (km)'**
  String get adminFormFieldRadius;

  /// No description provided for @adminFormRadiusTitle.
  ///
  /// In tr, this message translates to:
  /// **'Kabul yarıçapı: {km} km'**
  String adminFormRadiusTitle(String km);

  /// No description provided for @adminFormRadiusSlider.
  ///
  /// In tr, this message translates to:
  /// **'Kabul yarıçapı kaydırıcısı (1–100 km)'**
  String get adminFormRadiusSlider;

  /// No description provided for @adminFormRadiusHelp.
  ///
  /// In tr, this message translates to:
  /// **'Bu yarıçap içindeki tahminler tam puan alır. Şehir meydanı için 1 km, belirsiz kırsal sahne için 50 km önerilir.'**
  String get adminFormRadiusHelp;

  /// No description provided for @adminFormShownTexts.
  ///
  /// In tr, this message translates to:
  /// **'Oyuncuya gösterilen metinler'**
  String get adminFormShownTexts;

  /// No description provided for @adminFormFieldLocationLabelTr.
  ///
  /// In tr, this message translates to:
  /// **'Yer adı (TR)'**
  String get adminFormFieldLocationLabelTr;

  /// No description provided for @adminFormFieldLocationLabelEn.
  ///
  /// In tr, this message translates to:
  /// **'Yer adı (EN)'**
  String get adminFormFieldLocationLabelEn;

  /// No description provided for @adminFormFieldResultTitleTr.
  ///
  /// In tr, this message translates to:
  /// **'Cevap başlığı (TR)'**
  String get adminFormFieldResultTitleTr;

  /// No description provided for @adminFormFieldResultTitleEn.
  ///
  /// In tr, this message translates to:
  /// **'Cevap başlığı (EN)'**
  String get adminFormFieldResultTitleEn;

  /// No description provided for @adminFormFieldLocationLabelHelp.
  ///
  /// In tr, this message translates to:
  /// **'Tur sonunda gerçek konumun yanında yazar, ör. Galata Köprüsü, İstanbul'**
  String get adminFormFieldLocationLabelHelp;

  /// No description provided for @adminFormFieldResultTitleHelp.
  ///
  /// In tr, this message translates to:
  /// **'Tur sonunda “Doğru cevap” başlığı olarak görünür'**
  String get adminFormFieldResultTitleHelp;

  /// No description provided for @adminFormIssueCoordinateNotNumber.
  ///
  /// In tr, this message translates to:
  /// **'Sayı yaz, ör. 41.0136.'**
  String get adminFormIssueCoordinateNotNumber;

  /// No description provided for @adminFormIssueLatitudeRange.
  ///
  /// In tr, this message translates to:
  /// **'Enlem −90 ile 90 arasında olmalı.'**
  String get adminFormIssueLatitudeRange;

  /// No description provided for @adminFormIssueLongitudeRange.
  ///
  /// In tr, this message translates to:
  /// **'Boylam −180 ile 180 arasında olmalı.'**
  String get adminFormIssueLongitudeRange;

  /// No description provided for @adminFormIssueRadiusNotNumber.
  ///
  /// In tr, this message translates to:
  /// **'Yarıçap bir sayı olmalı.'**
  String get adminFormIssueRadiusNotNumber;

  /// No description provided for @adminFormIssueRadiusRange.
  ///
  /// In tr, this message translates to:
  /// **'Yarıçap 0\'dan büyük, en fazla 5000 km olmalı.'**
  String get adminFormIssueRadiusRange;

  /// No description provided for @adminFormIssueAnswerRequired.
  ///
  /// In tr, this message translates to:
  /// **'Bu alan zorunlu.'**
  String get adminFormIssueAnswerRequired;

  /// No description provided for @adminFormAnswerMissing.
  ///
  /// In tr, this message translates to:
  /// **'Cevap henüz kaydedilmedi; taslak alanları kaydedilir. Eksik: {parts}.'**
  String adminFormAnswerMissing(String parts);

  /// No description provided for @adminFormFieldAiModel.
  ///
  /// In tr, this message translates to:
  /// **'Model'**
  String get adminFormFieldAiModel;

  /// No description provided for @adminFormFieldAiDate.
  ///
  /// In tr, this message translates to:
  /// **'Üretim tarihi'**
  String get adminFormFieldAiDate;

  /// No description provided for @adminFormFieldAiDateHelp.
  ///
  /// In tr, this message translates to:
  /// **'YYYY-AA-GG biçiminde (ör. 2026-03-14); en erken 2000-01-01.'**
  String get adminFormFieldAiDateHelp;

  /// No description provided for @adminFormFieldAiPrompt.
  ///
  /// In tr, this message translates to:
  /// **'Prompt'**
  String get adminFormFieldAiPrompt;

  /// No description provided for @adminFormAiChecksLegend.
  ///
  /// In tr, this message translates to:
  /// **'Tarihsel kontrol (yayından önce zorunlu)'**
  String get adminFormAiChecksLegend;

  /// No description provided for @adminFormAiCheckClothing.
  ///
  /// In tr, this message translates to:
  /// **'Kıyafetler dönemine uygun'**
  String get adminFormAiCheckClothing;

  /// No description provided for @adminFormAiCheckArchitecture.
  ///
  /// In tr, this message translates to:
  /// **'Mimari dönemine uygun'**
  String get adminFormAiCheckArchitecture;

  /// No description provided for @adminFormAiCheckObjectsText.
  ///
  /// In tr, this message translates to:
  /// **'Araç, eşya ve yazılar dönemine uygun'**
  String get adminFormAiCheckObjectsText;

  /// No description provided for @adminFormSectionHints.
  ///
  /// In tr, this message translates to:
  /// **'İpucu kartları'**
  String get adminFormSectionHints;

  /// No description provided for @adminFormHintsNote.
  ///
  /// In tr, this message translates to:
  /// **'Sonuç ekranında gösterilir'**
  String get adminFormHintsNote;

  /// No description provided for @adminFormHintCard.
  ///
  /// In tr, this message translates to:
  /// **'İpucu {n}'**
  String adminFormHintCard(int n);

  /// No description provided for @adminFormHintTitleTr.
  ///
  /// In tr, this message translates to:
  /// **'Başlık (TR)'**
  String get adminFormHintTitleTr;

  /// No description provided for @adminFormHintTitleEn.
  ///
  /// In tr, this message translates to:
  /// **'Başlık (EN)'**
  String get adminFormHintTitleEn;

  /// No description provided for @adminFormHintBodyTr.
  ///
  /// In tr, this message translates to:
  /// **'Açıklama (TR)'**
  String get adminFormHintBodyTr;

  /// No description provided for @adminFormHintBodyEn.
  ///
  /// In tr, this message translates to:
  /// **'Açıklama (EN)'**
  String get adminFormHintBodyEn;

  /// No description provided for @adminFormSectionStory.
  ///
  /// In tr, this message translates to:
  /// **'Hikâye'**
  String get adminFormSectionStory;

  /// No description provided for @adminFormStoryNote.
  ///
  /// In tr, this message translates to:
  /// **'Tur bittikten sonra gösterilmek üzere'**
  String get adminFormStoryNote;

  /// No description provided for @adminFormFieldStoryTr.
  ///
  /// In tr, this message translates to:
  /// **'Hikâye (TR)'**
  String get adminFormFieldStoryTr;

  /// No description provided for @adminFormFieldStoryEn.
  ///
  /// In tr, this message translates to:
  /// **'Hikâye (EN)'**
  String get adminFormFieldStoryEn;

  /// No description provided for @adminFormFieldStoryUrl.
  ///
  /// In tr, this message translates to:
  /// **'Hikâye kaynağı bağlantısı'**
  String get adminFormFieldStoryUrl;

  /// No description provided for @adminFormSectionTags.
  ///
  /// In tr, this message translates to:
  /// **'Etiketler'**
  String get adminFormSectionTags;

  /// No description provided for @adminFormTagsNote.
  ///
  /// In tr, this message translates to:
  /// **'En fazla 10; küçük harf, rakam ve _'**
  String get adminFormTagsNote;

  /// No description provided for @adminFormFieldTag.
  ///
  /// In tr, this message translates to:
  /// **'Yeni etiket'**
  String get adminFormFieldTag;

  /// No description provided for @adminFormTagAdd.
  ///
  /// In tr, this message translates to:
  /// **'Ekle'**
  String get adminFormTagAdd;

  /// No description provided for @adminFormTagRemove.
  ///
  /// In tr, this message translates to:
  /// **'{tag} etiketini kaldır'**
  String adminFormTagRemove(String tag);

  /// No description provided for @adminFormTagsCount.
  ///
  /// In tr, this message translates to:
  /// **'{n} / 10 etiket'**
  String adminFormTagsCount(int n);

  /// No description provided for @adminFormTagIssueEmpty.
  ///
  /// In tr, this message translates to:
  /// **'Etiket için harf ya da rakam yaz.'**
  String get adminFormTagIssueEmpty;

  /// No description provided for @adminFormTagIssueLength.
  ///
  /// In tr, this message translates to:
  /// **'Etiket 2–32 karakter olmalı.'**
  String get adminFormTagIssueLength;

  /// No description provided for @adminFormTagIssueDuplicate.
  ///
  /// In tr, this message translates to:
  /// **'Bu etiket zaten ekli.'**
  String get adminFormTagIssueDuplicate;

  /// No description provided for @adminFormTagIssueFull.
  ///
  /// In tr, this message translates to:
  /// **'En fazla 10 etiket eklenebilir.'**
  String get adminFormTagIssueFull;

  /// No description provided for @adminFormIssueAiDateFormat.
  ///
  /// In tr, this message translates to:
  /// **'Tarih YYYY-AA-GG biçiminde ve geçerli bir gün olmalı.'**
  String get adminFormIssueAiDateFormat;

  /// No description provided for @adminFormIssueAiDateRange.
  ///
  /// In tr, this message translates to:
  /// **'Tarih 2000-01-01 ile yarın arasında olmalı.'**
  String get adminFormIssueAiDateRange;

  /// No description provided for @adminFormIssueStoryNeedsTr.
  ///
  /// In tr, this message translates to:
  /// **'İngilizce hikâye için Türkçesi de gerekir.'**
  String get adminFormIssueStoryNeedsTr;

  /// No description provided for @adminFormIssueHintIncomplete.
  ///
  /// In tr, this message translates to:
  /// **'Başladığın her ipucu kartında dört alan da dolu olmalı (başlık ve açıklama, TR ve EN).'**
  String get adminFormIssueHintIncomplete;

  /// No description provided for @adminFormIssueHintGap.
  ///
  /// In tr, this message translates to:
  /// **'İpucu kartlarını sırayla doldur; boş kartın ardına kart koyma.'**
  String get adminFormIssueHintGap;

  /// No description provided for @adminFormIssueTagsTooMany.
  ///
  /// In tr, this message translates to:
  /// **'En fazla 10 etiket olabilir.'**
  String get adminFormIssueTagsTooMany;

  /// No description provided for @adminFormIssueLicenseNotAllowed.
  ///
  /// In tr, this message translates to:
  /// **'Bu lisans kabul edilmiyor (Public Domain, CC0, CC BY, CC BY-SA).'**
  String get adminFormIssueLicenseNotAllowed;

  /// No description provided for @adminFormAnswerInvalid.
  ///
  /// In tr, this message translates to:
  /// **'Cevap kaydedilmedi: {parts} geçersiz.'**
  String adminFormAnswerInvalid(String parts);

  /// No description provided for @adminBulkOpen.
  ///
  /// In tr, this message translates to:
  /// **'Toplu içe aktar'**
  String get adminBulkOpen;

  /// No description provided for @adminBulkTitle.
  ///
  /// In tr, this message translates to:
  /// **'Toplu içe aktar'**
  String get adminBulkTitle;

  /// No description provided for @adminBulkBreadcrumb.
  ///
  /// In tr, this message translates to:
  /// **'Toplu içe aktar'**
  String get adminBulkBreadcrumb;

  /// No description provided for @adminBulkIntro.
  ///
  /// In tr, this message translates to:
  /// **'Bir CSV dosyası ve görseller seç. Satırlar TASLAK olarak eklenir; yayın her zaman görselin kendi formundan yapılır.'**
  String get adminBulkIntro;

  /// No description provided for @adminBulkHelp.
  ///
  /// In tr, this message translates to:
  /// **'Dönem ve bölge için veritabanı kodunu ya da görünen adı (Türkçe/İngilizce) yazabilirsin. Dosya adı \"file\" sütunuyla eşleşir (büyük/küçük harf fark etmez). Etiketler \"|\" ile ayrılır. Tek seferde en çok 100 satır ve 100 görsel.'**
  String get adminBulkHelp;

  /// No description provided for @adminBulkStepCsv.
  ///
  /// In tr, this message translates to:
  /// **'1. CSV dosyası'**
  String get adminBulkStepCsv;

  /// No description provided for @adminBulkPickCsv.
  ///
  /// In tr, this message translates to:
  /// **'CSV seç'**
  String get adminBulkPickCsv;

  /// No description provided for @adminBulkStepFiles.
  ///
  /// In tr, this message translates to:
  /// **'2. Görsel dosyaları'**
  String get adminBulkStepFiles;

  /// No description provided for @adminBulkPickFiles.
  ///
  /// In tr, this message translates to:
  /// **'Görselleri seç'**
  String get adminBulkPickFiles;

  /// No description provided for @adminBulkTemplate.
  ///
  /// In tr, this message translates to:
  /// **'Boş şablon CSV indir'**
  String get adminBulkTemplate;

  /// No description provided for @adminBulkCsvChosen.
  ///
  /// In tr, this message translates to:
  /// **'CSV: {name}'**
  String adminBulkCsvChosen(String name);

  /// No description provided for @adminBulkFilesChosen.
  ///
  /// In tr, this message translates to:
  /// **'{count, plural, =0{Görsel seçilmedi} =1{1 görsel seçildi} other{{count} görsel seçildi}}'**
  String adminBulkFilesChosen(int count);

  /// No description provided for @adminBulkMeasuring.
  ///
  /// In tr, this message translates to:
  /// **'Görsel boyutları okunuyor…'**
  String get adminBulkMeasuring;

  /// No description provided for @adminBulkPoolLoading.
  ///
  /// In tr, this message translates to:
  /// **'Mükerrer kontrolü için havuz taranıyor…'**
  String get adminBulkPoolLoading;

  /// No description provided for @adminBulkPoolPartial.
  ///
  /// In tr, this message translates to:
  /// **'Havuz kısmen tarandı (ilk 5.000 kayıt); mükerrer kontrolü eksik olabilir.'**
  String get adminBulkPoolPartial;

  /// No description provided for @adminBulkPoolFailed.
  ///
  /// In tr, this message translates to:
  /// **'Havuz taranamadı; mükerrer kontrolü yapılmıyor.'**
  String get adminBulkPoolFailed;

  /// No description provided for @adminBulkLoadFailed.
  ///
  /// In tr, this message translates to:
  /// **'Dönem ve bölge listesi okunamadı; CSV çözümlenemedi. Tekrar dene.'**
  String get adminBulkLoadFailed;

  /// No description provided for @adminBulkProblemNotUtf8.
  ///
  /// In tr, this message translates to:
  /// **'CSV UTF-8 olarak okunamadı. Dosyayı UTF-8 olarak kaydet.'**
  String get adminBulkProblemNotUtf8;

  /// No description provided for @adminBulkProblemMalformed.
  ///
  /// In tr, this message translates to:
  /// **'CSV biçimi bozuk (kapanmayan ya da yersiz tırnak).'**
  String get adminBulkProblemMalformed;

  /// No description provided for @adminBulkProblemNoHeader.
  ///
  /// In tr, this message translates to:
  /// **'CSV boş: başlık satırı yok.'**
  String get adminBulkProblemNoHeader;

  /// No description provided for @adminBulkProblemFileColumn.
  ///
  /// In tr, this message translates to:
  /// **'Başlık satırında \"file\" sütunu yok.'**
  String get adminBulkProblemFileColumn;

  /// No description provided for @adminBulkProblemDuplicateColumn.
  ///
  /// In tr, this message translates to:
  /// **'Başlık satırında aynı sütun birden çok kez var.'**
  String get adminBulkProblemDuplicateColumn;

  /// No description provided for @adminBulkProblemTooManyRows.
  ///
  /// In tr, this message translates to:
  /// **'CSV\'de en çok 100 satır olabilir; dosyayı gruplara böl.'**
  String get adminBulkProblemTooManyRows;

  /// No description provided for @adminBulkProblemTooManyFiles.
  ///
  /// In tr, this message translates to:
  /// **'En çok 100 görsel seçilebilir; gruplara böl.'**
  String get adminBulkProblemTooManyFiles;

  /// No description provided for @adminBulkProblemNoRows.
  ///
  /// In tr, this message translates to:
  /// **'CSV\'de veri satırı yok.'**
  String get adminBulkProblemNoRows;

  /// No description provided for @adminBulkUnknownColumns.
  ///
  /// In tr, this message translates to:
  /// **'Bilinmeyen sütunlar yok sayıldı: {columns}'**
  String adminBulkUnknownColumns(String columns);

  /// No description provided for @adminBulkUnusedFiles.
  ///
  /// In tr, this message translates to:
  /// **'CSV\'de adı geçmeyen {count} görsel var: {names}'**
  String adminBulkUnusedFiles(int count, String names);

  /// No description provided for @adminBulkSummary.
  ///
  /// In tr, this message translates to:
  /// **'{ready} hazır · {warnings} uyarı · {errors} hata'**
  String adminBulkSummary(int ready, int warnings, int errors);

  /// No description provided for @adminBulkStatusReady.
  ///
  /// In tr, this message translates to:
  /// **'Hazır'**
  String get adminBulkStatusReady;

  /// No description provided for @adminBulkStatusWarning.
  ///
  /// In tr, this message translates to:
  /// **'Uyarı'**
  String get adminBulkStatusWarning;

  /// No description provided for @adminBulkStatusError.
  ///
  /// In tr, this message translates to:
  /// **'Hata'**
  String get adminBulkStatusError;

  /// No description provided for @adminBulkStatusRunning.
  ///
  /// In tr, this message translates to:
  /// **'Yükleniyor'**
  String get adminBulkStatusRunning;

  /// No description provided for @adminBulkStatusAdded.
  ///
  /// In tr, this message translates to:
  /// **'Eklendi'**
  String get adminBulkStatusAdded;

  /// No description provided for @adminBulkStatusFailed.
  ///
  /// In tr, this message translates to:
  /// **'Başarısız'**
  String get adminBulkStatusFailed;

  /// No description provided for @adminBulkColRow.
  ///
  /// In tr, this message translates to:
  /// **'Satır'**
  String get adminBulkColRow;

  /// No description provided for @adminBulkColFile.
  ///
  /// In tr, this message translates to:
  /// **'Dosya'**
  String get adminBulkColFile;

  /// No description provided for @adminBulkColTitle.
  ///
  /// In tr, this message translates to:
  /// **'İç başlık'**
  String get adminBulkColTitle;

  /// No description provided for @adminBulkColStatus.
  ///
  /// In tr, this message translates to:
  /// **'Durum'**
  String get adminBulkColStatus;

  /// No description provided for @adminBulkColDetails.
  ///
  /// In tr, this message translates to:
  /// **'Ayrıntı'**
  String get adminBulkColDetails;

  /// No description provided for @adminBulkSelectAll.
  ///
  /// In tr, this message translates to:
  /// **'Hepsini seç'**
  String get adminBulkSelectAll;

  /// No description provided for @adminBulkStart.
  ///
  /// In tr, this message translates to:
  /// **'{count, plural, =1{1 satırı taslak olarak ekle} other{{count} satırı taslak olarak ekle}}'**
  String adminBulkStart(int count);

  /// No description provided for @adminBulkCancel.
  ///
  /// In tr, this message translates to:
  /// **'İptal'**
  String get adminBulkCancel;

  /// No description provided for @adminBulkCancelling.
  ///
  /// In tr, this message translates to:
  /// **'Durduruluyor… (süren satır biter)'**
  String get adminBulkCancelling;

  /// No description provided for @adminBulkReport.
  ///
  /// In tr, this message translates to:
  /// **'Rapor CSV\'si indir'**
  String get adminBulkReport;

  /// No description provided for @adminBulkOpenImage.
  ///
  /// In tr, this message translates to:
  /// **'Aç'**
  String get adminBulkOpenImage;

  /// No description provided for @adminBulkProgressLabel.
  ///
  /// In tr, this message translates to:
  /// **'İçe aktarma ilerlemesi'**
  String get adminBulkProgressLabel;

  /// No description provided for @adminBulkProgress.
  ///
  /// In tr, this message translates to:
  /// **'{done} / {total}'**
  String adminBulkProgress(int done, int total);

  /// No description provided for @adminBulkFinished.
  ///
  /// In tr, this message translates to:
  /// **'{done} eklendi, {failed} başarısız.'**
  String adminBulkFinished(int done, int failed);

  /// No description provided for @adminBulkStopLimit.
  ///
  /// In tr, this message translates to:
  /// **'Yükleme sınırı doldu (saatte en çok 1.000, aynı anda en çok 200 açık yükleme). Bir süre sonra aynı seçimle devam et. Kayıt oluşmayan yüklemelerin açık rezervasyonları 24 saat sonra boşalır.'**
  String get adminBulkStopLimit;

  /// No description provided for @adminBulkStopAuth.
  ///
  /// In tr, this message translates to:
  /// **'Oturum ya da yönetici doğrulaması düştü. Yeniden giriş yapıp devam et.'**
  String get adminBulkStopAuth;

  /// No description provided for @adminBulkOrphan.
  ///
  /// In tr, this message translates to:
  /// **'Dosya yüklendi ama kayıt oluşmadı (öksüz yükleme).'**
  String get adminBulkOrphan;

  /// No description provided for @adminBulkLeaveTitle.
  ///
  /// In tr, this message translates to:
  /// **'İçe aktarma sürüyor'**
  String get adminBulkLeaveTitle;

  /// No description provided for @adminBulkLeaveBody.
  ///
  /// In tr, this message translates to:
  /// **'Şimdi çıkarsan sıradaki satırlar eklenmez.'**
  String get adminBulkLeaveBody;

  /// No description provided for @adminBulkLeave.
  ///
  /// In tr, this message translates to:
  /// **'Çık'**
  String get adminBulkLeave;

  /// No description provided for @adminBulkStay.
  ///
  /// In tr, this message translates to:
  /// **'Kal'**
  String get adminBulkStay;

  /// No description provided for @adminBulkSaveFailed.
  ///
  /// In tr, this message translates to:
  /// **'Dosya indirilemedi.'**
  String get adminBulkSaveFailed;

  /// No description provided for @adminBulkIssueFileMissingCell.
  ///
  /// In tr, this message translates to:
  /// **'Dosya adı boş.'**
  String get adminBulkIssueFileMissingCell;

  /// No description provided for @adminBulkIssueFileNotFound.
  ///
  /// In tr, this message translates to:
  /// **'Bu ada sahip bir görsel seçilmedi.'**
  String get adminBulkIssueFileNotFound;

  /// No description provided for @adminBulkIssueFileAmbiguous.
  ///
  /// In tr, this message translates to:
  /// **'Bu adla birden çok görsel seçildi.'**
  String get adminBulkIssueFileAmbiguous;

  /// No description provided for @adminBulkIssueFileDuplicate.
  ///
  /// In tr, this message translates to:
  /// **'Bu dosya CSV\'de başka bir satırda da var.'**
  String get adminBulkIssueFileDuplicate;

  /// No description provided for @adminBulkIssueUnknownEra.
  ///
  /// In tr, this message translates to:
  /// **'Bilinmeyen dönem (kod ya da görünen ad yaz).'**
  String get adminBulkIssueUnknownEra;

  /// No description provided for @adminBulkIssueUnknownRegion.
  ///
  /// In tr, this message translates to:
  /// **'Bilinmeyen bölge (kod ya da görünen ad yaz).'**
  String get adminBulkIssueUnknownRegion;

  /// No description provided for @adminBulkIssueInvalidKind.
  ///
  /// In tr, this message translates to:
  /// **'\"kind\" real ya da ai olmalı.'**
  String get adminBulkIssueInvalidKind;

  /// No description provided for @adminBulkIssueInvalidBoolean.
  ///
  /// In tr, this message translates to:
  /// **'true ya da false (ya da boş) olmalı.'**
  String get adminBulkIssueInvalidBoolean;

  /// No description provided for @adminBulkIssueInvalidTag.
  ///
  /// In tr, this message translates to:
  /// **'Geçersiz etiket (2–32 karakter olmalı).'**
  String get adminBulkIssueInvalidTag;

  /// No description provided for @adminBulkIssueTooSmall.
  ///
  /// In tr, this message translates to:
  /// **'Çok küçük ({size}): uzun kenar en az 1000 piksel olmalı.'**
  String adminBulkIssueTooSmall(String size);

  /// No description provided for @adminBulkIssueSourceTooLarge.
  ///
  /// In tr, this message translates to:
  /// **'Dosya 50 MB\'tan büyük.'**
  String get adminBulkIssueSourceTooLarge;

  /// No description provided for @adminBulkIssueBelowPublish.
  ///
  /// In tr, this message translates to:
  /// **'{size}: yayın için uzun kenar 1600 piksel olmalı.'**
  String adminBulkIssueBelowPublish(String size);

  /// No description provided for @adminBulkIssueRatio.
  ///
  /// In tr, this message translates to:
  /// **'Oyunun 3:2 çerçevesinde kırpılır, yaklaşık %{percent} görünür.'**
  String adminBulkIssueRatio(String percent);

  /// No description provided for @adminBulkIssueSizeUnknown.
  ///
  /// In tr, this message translates to:
  /// **'Boyut okunamadı; kontrol yükleme sırasında yapılır.'**
  String get adminBulkIssueSizeUnknown;

  /// No description provided for @adminBulkIssueAnswerIncomplete.
  ///
  /// In tr, this message translates to:
  /// **'Cevap eksik: yalnız taslak alanları eklenir. Eksik: {columns}'**
  String adminBulkIssueAnswerIncomplete(String columns);

  /// No description provided for @adminBulkIssueIgnoredAi.
  ///
  /// In tr, this message translates to:
  /// **'Gerçek görselde AI alanları yok sayılır: {columns}'**
  String adminBulkIssueIgnoredAi(String columns);

  /// No description provided for @adminBulkIssueIgnoredSource.
  ///
  /// In tr, this message translates to:
  /// **'AI görselde kaynak alanları yok sayılır: {columns}'**
  String adminBulkIssueIgnoredSource(String columns);

  /// No description provided for @adminBulkIssuePoolTitle.
  ///
  /// In tr, this message translates to:
  /// **'Havuzda aynı iç başlık var.'**
  String get adminBulkIssuePoolTitle;

  /// No description provided for @adminBulkIssuePoolUrl.
  ///
  /// In tr, this message translates to:
  /// **'Havuzda aynı kaynak bağlantısı var.'**
  String get adminBulkIssuePoolUrl;

  /// No description provided for @adminBulkIssueCsvTitle.
  ///
  /// In tr, this message translates to:
  /// **'Bu iç başlık CSV\'de başka bir satırda da var.'**
  String get adminBulkIssueCsvTitle;

  /// No description provided for @adminBulkIssueCsvUrl.
  ///
  /// In tr, this message translates to:
  /// **'Bu kaynak bağlantısı CSV\'de başka bir satırda da var.'**
  String get adminBulkIssueCsvUrl;

  /// No description provided for @adminBulkColumnLine.
  ///
  /// In tr, this message translates to:
  /// **'{column}: {text}'**
  String adminBulkColumnLine(String column, String text);

  /// No description provided for @resultStoryTitle.
  ///
  /// In tr, this message translates to:
  /// **'Hikâye'**
  String get resultStoryTitle;

  /// No description provided for @resultStoryReadMore.
  ///
  /// In tr, this message translates to:
  /// **'Devamını oku'**
  String get resultStoryReadMore;

  /// No description provided for @resultStoryClose.
  ///
  /// In tr, this message translates to:
  /// **'Kapat'**
  String get resultStoryClose;

  /// No description provided for @resultStorySource.
  ///
  /// In tr, this message translates to:
  /// **'Kaynak'**
  String get resultStorySource;

  /// No description provided for @tourHelpButton.
  ///
  /// In tr, this message translates to:
  /// **'Nasıl oynanır?'**
  String get tourHelpButton;

  /// No description provided for @tourStepOf.
  ///
  /// In tr, this message translates to:
  /// **'Adım {current}/{total}'**
  String tourStepOf(int current, int total);

  /// No description provided for @tourStepSemantic.
  ///
  /// In tr, this message translates to:
  /// **'Adım {current}/{total}: {title}. {body}'**
  String tourStepSemantic(int current, int total, String title, String body);

  /// No description provided for @tourNext.
  ///
  /// In tr, this message translates to:
  /// **'İleri'**
  String get tourNext;

  /// No description provided for @tourBack.
  ///
  /// In tr, this message translates to:
  /// **'Geri'**
  String get tourBack;

  /// No description provided for @tourSkip.
  ///
  /// In tr, this message translates to:
  /// **'Turu atla'**
  String get tourSkip;

  /// No description provided for @tourStart.
  ///
  /// In tr, this message translates to:
  /// **'Başla'**
  String get tourStart;

  /// No description provided for @tourStep1Title.
  ///
  /// In tr, this message translates to:
  /// **'Fotoğrafa iyi bak'**
  String get tourStep1Title;

  /// No description provided for @tourStep1Body.
  ///
  /// In tr, this message translates to:
  /// **'Kıyafetler, araçlar ve binalar yıl ve yer için ipucu verir.'**
  String get tourStep1Body;

  /// No description provided for @tourStep2Title.
  ///
  /// In tr, this message translates to:
  /// **'Yeri haritada işaretle'**
  String get tourStep2Title;

  /// No description provided for @tourStep2Body.
  ///
  /// In tr, this message translates to:
  /// **'Fotoğrafın çekildiği yere haritada dokunarak ya da tıklayarak iğne bırak.'**
  String get tourStep2Body;

  /// No description provided for @tourStep3Title.
  ///
  /// In tr, this message translates to:
  /// **'Yılı seç'**
  String get tourStep3Title;

  /// No description provided for @tourStep3Body.
  ///
  /// In tr, this message translates to:
  /// **'Kaydırıcıyla ya da düğmelerle yılı ayarla. MÖ yıllar da mümkün.'**
  String get tourStep3Body;

  /// No description provided for @tourStep4Title.
  ///
  /// In tr, this message translates to:
  /// **'Tahminini gönder'**
  String get tourStep4Title;

  /// No description provided for @tourStep4Body.
  ///
  /// In tr, this message translates to:
  /// **'Yıla ve yere ne kadar yakınsan o kadar çok puan alırsın.'**
  String get tourStep4Body;

  /// No description provided for @adminImageErrorInvalidIds.
  ///
  /// In tr, this message translates to:
  /// **'Silinecek görsel seçimi geçersiz.'**
  String get adminImageErrorInvalidIds;

  /// No description provided for @adminImageErrorImageNotDeletable.
  ///
  /// In tr, this message translates to:
  /// **'Yalnızca hiç yayınlanmamış, arşivde olmayan taslaklar silinebilir.'**
  String get adminImageErrorImageNotDeletable;

  /// No description provided for @adminImageErrorImageInUse.
  ///
  /// In tr, this message translates to:
  /// **'Bu görsel bir oyunda ya da günlük sette kullanılmış; silinemez.'**
  String get adminImageErrorImageInUse;

  /// No description provided for @adminDeleteSelectAll.
  ///
  /// In tr, this message translates to:
  /// **'Taslakların hepsini seç'**
  String get adminDeleteSelectAll;

  /// No description provided for @adminDeleteSelectRow.
  ///
  /// In tr, this message translates to:
  /// **'{title} görselini seç'**
  String adminDeleteSelectRow(String title);

  /// No description provided for @adminDeleteSelectedCount.
  ///
  /// In tr, this message translates to:
  /// **'{count} seçili'**
  String adminDeleteSelectedCount(int count);

  /// No description provided for @adminDeleteSelected.
  ///
  /// In tr, this message translates to:
  /// **'Seçilenleri sil'**
  String get adminDeleteSelected;

  /// No description provided for @adminDeleteClearSelection.
  ///
  /// In tr, this message translates to:
  /// **'Seçimi temizle'**
  String get adminDeleteClearSelection;

  /// No description provided for @adminDeleteConfirmTitle.
  ///
  /// In tr, this message translates to:
  /// **'Taslaklar silinsin mi?'**
  String get adminDeleteConfirmTitle;

  /// No description provided for @adminDeleteConfirmBody.
  ///
  /// In tr, this message translates to:
  /// **'{count} taslak kalıcı olarak silinecek. Geri alınamaz.'**
  String adminDeleteConfirmBody(int count);

  /// No description provided for @adminDeleteConfirmAction.
  ///
  /// In tr, this message translates to:
  /// **'Kalıcı olarak sil'**
  String get adminDeleteConfirmAction;

  /// No description provided for @adminDeleteDone.
  ///
  /// In tr, this message translates to:
  /// **'{deleted} taslak silindi.'**
  String adminDeleteDone(int deleted);

  /// No description provided for @adminDeletePartial.
  ///
  /// In tr, this message translates to:
  /// **'{deleted} taslak silindi, {skipped} görsel silinemedi.'**
  String adminDeletePartial(int deleted, int skipped);

  /// No description provided for @adminDeleteNone.
  ///
  /// In tr, this message translates to:
  /// **'Hiçbir taslak silinemedi.'**
  String get adminDeleteNone;

  /// No description provided for @adminDeleteBusy.
  ///
  /// In tr, this message translates to:
  /// **'Siliniyor…'**
  String get adminDeleteBusy;

  /// No description provided for @adminPublishSelected.
  ///
  /// In tr, this message translates to:
  /// **'Seçilenleri yayınla'**
  String get adminPublishSelected;

  /// No description provided for @adminPublishConfirmTitle.
  ///
  /// In tr, this message translates to:
  /// **'Taslaklar yayınlansın mı?'**
  String get adminPublishConfirmTitle;

  /// No description provided for @adminPublishConfirmBody.
  ///
  /// In tr, this message translates to:
  /// **'{count} taslak sırayla yayınlanacak ve oyunda görünmeye başlayacak. Yayın şartlarını karşılamayanlar taslak kalır.'**
  String adminPublishConfirmBody(int count);

  /// No description provided for @adminPublishConfirmAction.
  ///
  /// In tr, this message translates to:
  /// **'Yayınla'**
  String get adminPublishConfirmAction;

  /// No description provided for @adminPublishProgressLabel.
  ///
  /// In tr, this message translates to:
  /// **'Yayınlama ilerlemesi'**
  String get adminPublishProgressLabel;

  /// No description provided for @adminPublishProgress.
  ///
  /// In tr, this message translates to:
  /// **'{done} / {total}'**
  String adminPublishProgress(int done, int total);

  /// No description provided for @adminPublishStop.
  ///
  /// In tr, this message translates to:
  /// **'Durdur'**
  String get adminPublishStop;

  /// No description provided for @adminPublishStopping.
  ///
  /// In tr, this message translates to:
  /// **'Durduruluyor… (süren görsel biter)'**
  String get adminPublishStopping;

  /// No description provided for @adminPublishDone.
  ///
  /// In tr, this message translates to:
  /// **'{done} yayınlandı.'**
  String adminPublishDone(int done);

  /// No description provided for @adminPublishPartial.
  ///
  /// In tr, this message translates to:
  /// **'{done} yayınlandı, {failed} yayınlanamadı.'**
  String adminPublishPartial(int done, int failed);

  /// No description provided for @adminPublishUntried.
  ///
  /// In tr, this message translates to:
  /// **'{count} görsel denenmedi, seçili kaldı.'**
  String adminPublishUntried(int count);

  /// No description provided for @adminFormDelete.
  ///
  /// In tr, this message translates to:
  /// **'Kalıcı olarak sil'**
  String get adminFormDelete;

  /// No description provided for @guessFitAll.
  ///
  /// In tr, this message translates to:
  /// **'Tamamını gör'**
  String get guessFitAll;

  /// No description provided for @guessFitFill.
  ///
  /// In tr, this message translates to:
  /// **'Ekranı kapla'**
  String get guessFitFill;

  /// No description provided for @guessHintsPanelTitle.
  ///
  /// In tr, this message translates to:
  /// **'İpuçları'**
  String get guessHintsPanelTitle;

  /// No description provided for @guessHintsCollapse.
  ///
  /// In tr, this message translates to:
  /// **'İpuçlarını daralt'**
  String get guessHintsCollapse;

  /// No description provided for @guessHintsExpand.
  ///
  /// In tr, this message translates to:
  /// **'İpuçlarını aç'**
  String get guessHintsExpand;

  /// No description provided for @guessMapShrink.
  ///
  /// In tr, this message translates to:
  /// **'Haritayı küçült'**
  String get guessMapShrink;

  /// No description provided for @guessMapDone.
  ///
  /// In tr, this message translates to:
  /// **'Tamam'**
  String get guessMapDone;

  /// No description provided for @guessRoundBoxesSemantic.
  ///
  /// In tr, this message translates to:
  /// **'Tur {current} / {total}'**
  String guessRoundBoxesSemantic(int current, int total);

  /// No description provided for @guessScoreShort.
  ///
  /// In tr, this message translates to:
  /// **'Puan'**
  String get guessScoreShort;

  /// No description provided for @guessScoreSemantic.
  ///
  /// In tr, this message translates to:
  /// **'Toplam puan {score}'**
  String guessScoreSemantic(String score);

  /// No description provided for @guessHintAction.
  ///
  /// In tr, this message translates to:
  /// **'İpucu aç, {points} puan'**
  String guessHintAction(int points);

  /// No description provided for @guessYearFlapSemantic.
  ///
  /// In tr, this message translates to:
  /// **'Seçilen yıl {year}'**
  String guessYearFlapSemantic(String year);

  /// No description provided for @guessMapHintClick.
  ///
  /// In tr, this message translates to:
  /// **'Haritaya tıkla, iğneni bırak'**
  String get guessMapHintClick;

  /// No description provided for @guessMapHintTap.
  ///
  /// In tr, this message translates to:
  /// **'Haritaya dokun, iğneni bırak'**
  String get guessMapHintTap;

  /// No description provided for @guessResultHintPenaltyShort.
  ///
  /// In tr, this message translates to:
  /// **'İpucu −{penalty}'**
  String guessResultHintPenaltyShort(String penalty);

  /// No description provided for @guessMobileMapExpand.
  ///
  /// In tr, this message translates to:
  /// **'Haritayı tam ekran aç'**
  String get guessMobileMapExpand;

  /// No description provided for @playPoolCaption.
  ///
  /// In tr, this message translates to:
  /// **'fotoğraf var'**
  String get playPoolCaption;

  /// No description provided for @playPhotosLink.
  ///
  /// In tr, this message translates to:
  /// **'Fotoğraflar'**
  String get playPhotosLink;

  /// No description provided for @dailyTodayLeft.
  ///
  /// In tr, this message translates to:
  /// **'Bugünün oyunu için kalan süre'**
  String get dailyTodayLeft;

  /// No description provided for @dailyPlayFree.
  ///
  /// In tr, this message translates to:
  /// **'Serbest oyna'**
  String get dailyPlayFree;

  /// No description provided for @dailyDoneTitle.
  ///
  /// In tr, this message translates to:
  /// **'Bugünlük bu kadar'**
  String get dailyDoneTitle;

  /// No description provided for @dailyFrame.
  ///
  /// In tr, this message translates to:
  /// **'{n}. kare'**
  String dailyFrame(int n);

  /// No description provided for @dailyBestFrame.
  ///
  /// In tr, this message translates to:
  /// **'En iyi karen {n}. kare, {score} puan.'**
  String dailyBestFrame(int n, String score);

  /// No description provided for @dailyTomorrow.
  ///
  /// In tr, this message translates to:
  /// **'Yarın 5 yeni fotoğraf var.'**
  String get dailyTomorrow;

  /// No description provided for @gameOverOutOf.
  ///
  /// In tr, this message translates to:
  /// **'{max} üzerinden'**
  String gameOverOutOf(String max);

  /// No description provided for @gameOverSummaryBest.
  ///
  /// In tr, this message translates to:
  /// **'{max} üzerinden · En iyi karen {best}'**
  String gameOverSummaryBest(String max, String best);

  /// No description provided for @gameOverSummaryBestHardest.
  ///
  /// In tr, this message translates to:
  /// **'{max} üzerinden · En iyi karen {best}, en zoru {hardest}'**
  String gameOverSummaryBestHardest(String max, String best, String hardest);

  /// No description provided for @gameOverPlayAgain.
  ///
  /// In tr, this message translates to:
  /// **'Yeniden oyna'**
  String get gameOverPlayAgain;

  /// No description provided for @gameOverSaveScore.
  ///
  /// In tr, this message translates to:
  /// **'Skorunu kaydet'**
  String get gameOverSaveScore;

  /// No description provided for @gameOverYouSaid.
  ///
  /// In tr, this message translates to:
  /// **'Sen {year} dedin · {detail}'**
  String gameOverYouSaid(String year, String detail);

  /// No description provided for @gameOverSpotOn.
  ///
  /// In tr, this message translates to:
  /// **'tam isabet'**
  String get gameOverSpotOn;

  /// No description provided for @gameOverStory.
  ///
  /// In tr, this message translates to:
  /// **'Hikâyesi'**
  String get gameOverStory;

  /// No description provided for @gameOverStorySemantic.
  ///
  /// In tr, this message translates to:
  /// **'{title}: hikâyesi'**
  String gameOverStorySemantic(String title);

  /// No description provided for @gameOverDownloadShort.
  ///
  /// In tr, this message translates to:
  /// **'İndir'**
  String get gameOverDownloadShort;

  /// No description provided for @gameOverScoreCardTitle.
  ///
  /// In tr, this message translates to:
  /// **'Skor kartın'**
  String get gameOverScoreCardTitle;

  /// No description provided for @gameOverFramesSemantic.
  ///
  /// In tr, this message translates to:
  /// **'Oynadığın kareler'**
  String get gameOverFramesSemantic;

  /// No description provided for @profileEraBest.
  ///
  /// In tr, this message translates to:
  /// **'En güçlü dönemin {best}.'**
  String profileEraBest(String best);

  /// No description provided for @profileEraWorst.
  ///
  /// In tr, this message translates to:
  /// **'{worst} döneminden birkaç oyun ortalamanı yükseltir.'**
  String profileEraWorst(String worst);

  /// No description provided for @profileEditIdentity.
  ///
  /// In tr, this message translates to:
  /// **'Adını ve avatarını değiştir'**
  String get profileEditIdentity;

  /// No description provided for @profileClose.
  ///
  /// In tr, this message translates to:
  /// **'Kapat'**
  String get profileClose;

  /// No description provided for @legalTermsShort.
  ///
  /// In tr, this message translates to:
  /// **'Koşullar'**
  String get legalTermsShort;

  /// No description provided for @legalPrivacyShort.
  ///
  /// In tr, this message translates to:
  /// **'Gizlilik'**
  String get legalPrivacyShort;

  /// No description provided for @legalKvkkShort.
  ///
  /// In tr, this message translates to:
  /// **'KVKK'**
  String get legalKvkkShort;

  /// No description provided for @loginFilmTitle.
  ///
  /// In tr, this message translates to:
  /// **'Oyunların kaybolmasın'**
  String get loginFilmTitle;

  /// No description provided for @roomNav.
  ///
  /// In tr, this message translates to:
  /// **'Arkadaşlarla'**
  String get roomNav;

  /// No description provided for @roomCreateTitle.
  ///
  /// In tr, this message translates to:
  /// **'Oda kur'**
  String get roomCreateTitle;

  /// No description provided for @roomCreateSubtitle.
  ///
  /// In tr, this message translates to:
  /// **'En fazla 10 kişi, herkese aynı 5 fotoğraf'**
  String get roomCreateSubtitle;

  /// No description provided for @roomCreate.
  ///
  /// In tr, this message translates to:
  /// **'Odayı kur'**
  String get roomCreate;

  /// No description provided for @roomCreating.
  ///
  /// In tr, this message translates to:
  /// **'Oda kuruluyor'**
  String get roomCreating;

  /// No description provided for @roomTime30s.
  ///
  /// In tr, this message translates to:
  /// **'30 saniye'**
  String get roomTime30s;

  /// No description provided for @roomTime1m.
  ///
  /// In tr, this message translates to:
  /// **'1 dakika'**
  String get roomTime1m;

  /// No description provided for @roomTime2m.
  ///
  /// In tr, this message translates to:
  /// **'2 dakika'**
  String get roomTime2m;

  /// No description provided for @roomKindAiShort.
  ///
  /// In tr, this message translates to:
  /// **'AI'**
  String get roomKindAiShort;

  /// No description provided for @roomFewPhotos.
  ///
  /// In tr, this message translates to:
  /// **'Bu seçimle yeterli fotoğraf yok. Seçimi genişlet.'**
  String get roomFewPhotos;

  /// No description provided for @roomCodeTitle.
  ///
  /// In tr, this message translates to:
  /// **'Kodun mu var?'**
  String get roomCodeTitle;

  /// No description provided for @roomCodeHint.
  ///
  /// In tr, this message translates to:
  /// **'Arkadaşının gönderdiği 6 karakteri yaz'**
  String get roomCodeHint;

  /// No description provided for @roomCodeRejected.
  ///
  /// In tr, this message translates to:
  /// **'Bu karakter kodlarda kullanılmaz'**
  String get roomCodeRejected;

  /// No description provided for @roomCodeField.
  ///
  /// In tr, this message translates to:
  /// **'Oda kodu, 6 karakter'**
  String get roomCodeField;

  /// No description provided for @roomEnter.
  ///
  /// In tr, this message translates to:
  /// **'Odaya gir'**
  String get roomEnter;

  /// No description provided for @roomLookTitle.
  ///
  /// In tr, this message translates to:
  /// **'Odada böyle görüneceksin'**
  String get roomLookTitle;

  /// No description provided for @roomNameLabel.
  ///
  /// In tr, this message translates to:
  /// **'Odada görünecek adın'**
  String get roomNameLabel;

  /// No description provided for @roomChangeAvatar.
  ///
  /// In tr, this message translates to:
  /// **'Avatarı değiştir'**
  String get roomChangeAvatar;

  /// No description provided for @roomChange.
  ///
  /// In tr, this message translates to:
  /// **'Değiştir'**
  String get roomChange;

  /// No description provided for @roomFromProfile.
  ///
  /// In tr, this message translates to:
  /// **'Profilinden geliyor'**
  String get roomFromProfile;

  /// No description provided for @roomLobby.
  ///
  /// In tr, this message translates to:
  /// **'Lobi'**
  String get roomLobby;

  /// No description provided for @roomLobbyCount.
  ///
  /// In tr, this message translates to:
  /// **'{max} kişiden {here, select, 0{0\'ı} 1{1\'i} 2{2\'si} 3{3\'ü} 4{4\'ü} 5{5\'i} 6{6\'sı} 7{7\'si} 8{8\'i} 9{9\'u} 10{10\'u} other{{here}}} burada, {ready, select, 0{0\'ı} 1{1\'i} 2{2\'si} 3{3\'ü} 4{4\'ü} 5{5\'i} 6{6\'sı} 7{7\'si} 8{8\'i} 9{9\'u} 10{10\'u} other{{ready}}} hazır'**
  String roomLobbyCount(int max, String here, String ready);

  /// No description provided for @roomLobbyCountNoneReady.
  ///
  /// In tr, this message translates to:
  /// **'{max} kişiden {here, select, 0{0\'ı} 1{1\'i} 2{2\'si} 3{3\'ü} 4{4\'ü} 5{5\'i} 6{6\'sı} 7{7\'si} 8{8\'i} 9{9\'u} 10{10\'u} other{{here}}} burada, henüz hazır olan yok'**
  String roomLobbyCountNoneReady(int max, String here);

  /// No description provided for @roomLobbyHere.
  ///
  /// In tr, this message translates to:
  /// **'{here} kişi burada'**
  String roomLobbyHere(int here);

  /// No description provided for @roomLobbyReady.
  ///
  /// In tr, this message translates to:
  /// **'{ready, select, 0{0\'ı} 1{1\'i} 2{2\'si} 3{3\'ü} 4{4\'ü} 5{5\'i} 6{6\'sı} 7{7\'si} 8{8\'i} 9{9\'u} 10{10\'u} other{{ready}}} hazır'**
  String roomLobbyReady(String ready);

  /// No description provided for @roomCodeLabel.
  ///
  /// In tr, this message translates to:
  /// **'Oda kodu'**
  String get roomCodeLabel;

  /// No description provided for @roomCopyLink.
  ///
  /// In tr, this message translates to:
  /// **'Linki kopyala'**
  String get roomCopyLink;

  /// No description provided for @roomLinkCopied.
  ///
  /// In tr, this message translates to:
  /// **'Link kopyalandı'**
  String get roomLinkCopied;

  /// No description provided for @roomLinkCopyFailed.
  ///
  /// In tr, this message translates to:
  /// **'Link kopyalanamadı. Kodu elle paylaş.'**
  String get roomLinkCopyFailed;

  /// No description provided for @roomWhatsApp.
  ///
  /// In tr, this message translates to:
  /// **'WhatsApp\'ta paylaş'**
  String get roomWhatsApp;

  /// No description provided for @roomWhatsAppShort.
  ///
  /// In tr, this message translates to:
  /// **'WhatsApp'**
  String get roomWhatsAppShort;

  /// No description provided for @roomInvite.
  ///
  /// In tr, this message translates to:
  /// **'PastPin\'de odama gel! Kod: {code} {link}'**
  String roomInvite(String code, String link);

  /// No description provided for @roomShowQr.
  ///
  /// In tr, this message translates to:
  /// **'Karekodu göster'**
  String get roomShowQr;

  /// No description provided for @roomQr.
  ///
  /// In tr, this message translates to:
  /// **'Karekod'**
  String get roomQr;

  /// No description provided for @roomClose.
  ///
  /// In tr, this message translates to:
  /// **'Kapat'**
  String get roomClose;

  /// No description provided for @roomStatusOwner.
  ///
  /// In tr, this message translates to:
  /// **'Oda sahibi'**
  String get roomStatusOwner;

  /// No description provided for @roomStatusReady.
  ///
  /// In tr, this message translates to:
  /// **'Hazır'**
  String get roomStatusReady;

  /// No description provided for @roomStatusGuest.
  ///
  /// In tr, this message translates to:
  /// **'Misafir'**
  String get roomStatusGuest;

  /// No description provided for @roomStatusWaiting.
  ///
  /// In tr, this message translates to:
  /// **'Bekleniyor'**
  String get roomStatusWaiting;

  /// No description provided for @roomStatusOffline.
  ///
  /// In tr, this message translates to:
  /// **'Bağlantı yok'**
  String get roomStatusOffline;

  /// No description provided for @roomYou.
  ///
  /// In tr, this message translates to:
  /// **'Sen'**
  String get roomYou;

  /// No description provided for @roomInviteSeat.
  ///
  /// In tr, this message translates to:
  /// **'Arkadaşını çağır'**
  String get roomInviteSeat;

  /// No description provided for @roomInviteSeatShort.
  ///
  /// In tr, this message translates to:
  /// **'Çağır'**
  String get roomInviteSeatShort;

  /// No description provided for @roomInviteSeatSemantic.
  ///
  /// In tr, this message translates to:
  /// **'Boş koltuk, linki kopyala'**
  String get roomInviteSeatSemantic;

  /// No description provided for @roomSettingsTitle.
  ///
  /// In tr, this message translates to:
  /// **'Oyun ayarları'**
  String get roomSettingsTitle;

  /// No description provided for @roomSettingsShort.
  ///
  /// In tr, this message translates to:
  /// **'Ayarlar'**
  String get roomSettingsShort;

  /// No description provided for @roomSettingsChanged.
  ///
  /// In tr, this message translates to:
  /// **'Ayarlar değişti.'**
  String get roomSettingsChanged;

  /// No description provided for @roomSave.
  ///
  /// In tr, this message translates to:
  /// **'Kaydet'**
  String get roomSave;

  /// No description provided for @roomSaving.
  ///
  /// In tr, this message translates to:
  /// **'Kaydediliyor'**
  String get roomSaving;

  /// No description provided for @roomCancel.
  ///
  /// In tr, this message translates to:
  /// **'Vazgeç'**
  String get roomCancel;

  /// No description provided for @roomStart.
  ///
  /// In tr, this message translates to:
  /// **'Oyunu başlat'**
  String get roomStart;

  /// No description provided for @roomStartNote.
  ///
  /// In tr, this message translates to:
  /// **'Herkesi beklemek zorunda değilsin'**
  String get roomStartNote;

  /// No description provided for @roomStartNeedsTwo.
  ///
  /// In tr, this message translates to:
  /// **'En az 2 kişi gerekli'**
  String get roomStartNeedsTwo;

  /// No description provided for @roomReady.
  ///
  /// In tr, this message translates to:
  /// **'Hazırım'**
  String get roomReady;

  /// No description provided for @roomNotReady.
  ///
  /// In tr, this message translates to:
  /// **'Hazır değilim'**
  String get roomNotReady;

  /// No description provided for @roomLeave.
  ///
  /// In tr, this message translates to:
  /// **'Odadan ayrıl'**
  String get roomLeave;

  /// No description provided for @roomLeaveShort.
  ///
  /// In tr, this message translates to:
  /// **'Ayrıl'**
  String get roomLeaveShort;

  /// No description provided for @roomNameNotUsed.
  ///
  /// In tr, this message translates to:
  /// **'\"{name}\" bu odada kullanılamıyor. Adın şimdilik {current}.'**
  String roomNameNotUsed(String name, String current);

  /// No description provided for @roomNowOwner.
  ///
  /// In tr, this message translates to:
  /// **'Artık oda sahibi sensin.'**
  String get roomNowOwner;

  /// No description provided for @roomKickSemantic.
  ///
  /// In tr, this message translates to:
  /// **'{name} adlı oyuncuyu çıkar'**
  String roomKickSemantic(String name);

  /// No description provided for @roomEditMe.
  ///
  /// In tr, this message translates to:
  /// **'Adını ve avatarını değiştir'**
  String get roomEditMe;

  /// No description provided for @roomKickTitle.
  ///
  /// In tr, this message translates to:
  /// **'{name} odadan çıkarılsın mı?'**
  String roomKickTitle(String name);

  /// No description provided for @roomKickBody.
  ///
  /// In tr, this message translates to:
  /// **'Bu odaya yeniden giremez.'**
  String get roomKickBody;

  /// No description provided for @roomKickConfirm.
  ///
  /// In tr, this message translates to:
  /// **'Odadan çıkar'**
  String get roomKickConfirm;

  /// No description provided for @roomIdentityTitle.
  ///
  /// In tr, this message translates to:
  /// **'Odadaki adın ve avatarın'**
  String get roomIdentityTitle;

  /// No description provided for @roomIdentityName.
  ///
  /// In tr, this message translates to:
  /// **'Odadaki adın'**
  String get roomIdentityName;

  /// No description provided for @roomConnecting.
  ///
  /// In tr, this message translates to:
  /// **'Odaya giriliyor'**
  String get roomConnecting;

  /// No description provided for @roomReconnecting.
  ///
  /// In tr, this message translates to:
  /// **'Bağlantı koptu, yeniden bağlanılıyor'**
  String get roomReconnecting;

  /// No description provided for @roomNotFoundTitle.
  ///
  /// In tr, this message translates to:
  /// **'Bu odayı bulamadık'**
  String get roomNotFoundTitle;

  /// No description provided for @roomNotFoundBody.
  ///
  /// In tr, this message translates to:
  /// **'Kod yanlış olabilir ya da oda kapanmıştır.'**
  String get roomNotFoundBody;

  /// No description provided for @roomFullTitle.
  ///
  /// In tr, this message translates to:
  /// **'Oda dolu'**
  String get roomFullTitle;

  /// No description provided for @roomFullBody.
  ///
  /// In tr, this message translates to:
  /// **'Bu odada 10 kişi var. Biri ayrılırsa girebilirsin.'**
  String get roomFullBody;

  /// No description provided for @roomAttemptsTitle.
  ///
  /// In tr, this message translates to:
  /// **'Biraz bekle'**
  String get roomAttemptsTitle;

  /// No description provided for @roomAttemptsMinutes.
  ///
  /// In tr, this message translates to:
  /// **'Çok fazla yanlış kod denendi. {count} dakika sonra tekrar deneyebilirsin.'**
  String roomAttemptsMinutes(int count);

  /// No description provided for @roomAttemptsSeconds.
  ///
  /// In tr, this message translates to:
  /// **'Çok fazla yanlış kod denendi. {count} saniye sonra tekrar deneyebilirsin.'**
  String roomAttemptsSeconds(int count);

  /// No description provided for @roomAttemptsOver.
  ///
  /// In tr, this message translates to:
  /// **'Şimdi tekrar deneyebilirsin.'**
  String get roomAttemptsOver;

  /// No description provided for @roomOtherTitle.
  ///
  /// In tr, this message translates to:
  /// **'Zaten bir odadasın'**
  String get roomOtherTitle;

  /// No description provided for @roomOtherBody.
  ///
  /// In tr, this message translates to:
  /// **'{code} kodlu odadasın. Buraya geçersen oradan ayrılırsın.'**
  String roomOtherBody(String code);

  /// No description provided for @roomOtherBodyGame.
  ///
  /// In tr, this message translates to:
  /// **'{code} kodlu odada oyunun sürüyor. Buraya geçersen oyunun yarıda kalır.'**
  String roomOtherBodyGame(String code);

  /// No description provided for @roomOtherCreateBody.
  ///
  /// In tr, this message translates to:
  /// **'{code} kodlu odadasın. Yeni oda kurarsan oradan ayrılırsın.'**
  String roomOtherCreateBody(String code);

  /// No description provided for @roomOtherSwitch.
  ///
  /// In tr, this message translates to:
  /// **'Bu odaya geç'**
  String get roomOtherSwitch;

  /// No description provided for @roomOtherBack.
  ///
  /// In tr, this message translates to:
  /// **'Eski odama dön'**
  String get roomOtherBack;

  /// No description provided for @roomRunningTitle.
  ///
  /// In tr, this message translates to:
  /// **'Oyun sürüyor'**
  String get roomRunningTitle;

  /// No description provided for @roomRunningBody.
  ///
  /// In tr, this message translates to:
  /// **'Bitince seni kendiliğinden içeri alacağız. Bu sayfayı açık tut.'**
  String get roomRunningBody;

  /// No description provided for @roomFilledTitle.
  ///
  /// In tr, this message translates to:
  /// **'Oda doldu'**
  String get roomFilledTitle;

  /// No description provided for @roomFilledBody.
  ///
  /// In tr, this message translates to:
  /// **'Oyun bitti ama yer kalmadı.'**
  String get roomFilledBody;

  /// No description provided for @roomKickedTitle.
  ///
  /// In tr, this message translates to:
  /// **'Odadan çıkarıldın'**
  String get roomKickedTitle;

  /// No description provided for @roomKickedBody.
  ///
  /// In tr, this message translates to:
  /// **'Oda sahibi seni çıkardı. Bu odaya yeniden giremezsin.'**
  String get roomKickedBody;

  /// No description provided for @roomClosedTitle.
  ///
  /// In tr, this message translates to:
  /// **'Oda kapandı'**
  String get roomClosedTitle;

  /// No description provided for @roomClosedBody.
  ///
  /// In tr, this message translates to:
  /// **'Bu odanın süresi doldu.'**
  String get roomClosedBody;

  /// No description provided for @roomLeftTitle.
  ///
  /// In tr, this message translates to:
  /// **'Odadan ayrıldın'**
  String get roomLeftTitle;

  /// No description provided for @roomLeftBody.
  ///
  /// In tr, this message translates to:
  /// **'Başka bir sekmede bu odadan ayrıldın.'**
  String get roomLeftBody;

  /// No description provided for @roomAccountTitle.
  ///
  /// In tr, this message translates to:
  /// **'Hesabın değişti'**
  String get roomAccountTitle;

  /// No description provided for @roomAccountBody.
  ///
  /// In tr, this message translates to:
  /// **'Bu odaya diğer hesabınla girmiştin.'**
  String get roomAccountBody;

  /// No description provided for @roomAccountEnter.
  ///
  /// In tr, this message translates to:
  /// **'Bu hesapla gir'**
  String get roomAccountEnter;

  /// No description provided for @roomSignedOutTitle.
  ///
  /// In tr, this message translates to:
  /// **'Oturumun kapandı'**
  String get roomSignedOutTitle;

  /// No description provided for @roomSignedOutBody.
  ///
  /// In tr, this message translates to:
  /// **'Devam etmek için odaya yeniden gir.'**
  String get roomSignedOutBody;

  /// No description provided for @roomEnterAgain.
  ///
  /// In tr, this message translates to:
  /// **'Yeniden gir'**
  String get roomEnterAgain;

  /// No description provided for @roomFailedTitle.
  ///
  /// In tr, this message translates to:
  /// **'Odaya girilemedi'**
  String get roomFailedTitle;

  /// No description provided for @roomRetry.
  ///
  /// In tr, this message translates to:
  /// **'Tekrar dene'**
  String get roomRetry;

  /// No description provided for @roomOtherRoom.
  ///
  /// In tr, this message translates to:
  /// **'Başka oda'**
  String get roomOtherRoom;

  /// No description provided for @roomCreateNew.
  ///
  /// In tr, this message translates to:
  /// **'Yeni oda kur'**
  String get roomCreateNew;

  /// No description provided for @roomBackIn.
  ///
  /// In tr, this message translates to:
  /// **'Odaya dön'**
  String get roomBackIn;

  /// No description provided for @roomGetReady.
  ///
  /// In tr, this message translates to:
  /// **'Hazır ol!'**
  String get roomGetReady;

  /// No description provided for @roomFirstPhoto.
  ///
  /// In tr, this message translates to:
  /// **'İlk fotoğraf geliyor'**
  String get roomFirstPhoto;

  /// No description provided for @roomCountPhotos.
  ///
  /// In tr, this message translates to:
  /// **'{count, plural, other{fotoğraf}}'**
  String roomCountPhotos(int count);

  /// No description provided for @roomCountSeconds.
  ///
  /// In tr, this message translates to:
  /// **'saniye her tur'**
  String get roomCountSeconds;

  /// No description provided for @roomCountMinutes.
  ///
  /// In tr, this message translates to:
  /// **'{count, plural, other{dakika her tur}}'**
  String roomCountMinutes(int count);

  /// No description provided for @roomCountPlayers.
  ///
  /// In tr, this message translates to:
  /// **'{count, plural, other{oyuncu}}'**
  String roomCountPlayers(int count);

  /// No description provided for @roomGuessedCount.
  ///
  /// In tr, this message translates to:
  /// **'{done} / {all}'**
  String roomGuessedCount(int done, int all);

  /// No description provided for @roomGuessedWord.
  ///
  /// In tr, this message translates to:
  /// **'tahmin etti'**
  String get roomGuessedWord;

  /// No description provided for @roomGuessedSemantic.
  ///
  /// In tr, this message translates to:
  /// **'{all} kişiden {done} kişi tahmin etti'**
  String roomGuessedSemantic(int done, int all);

  /// No description provided for @roomFaceSemantic.
  ///
  /// In tr, this message translates to:
  /// **'{name}: {status}'**
  String roomFaceSemantic(String name, String status);

  /// No description provided for @roomClock.
  ///
  /// In tr, this message translates to:
  /// **'Süre'**
  String get roomClock;

  /// No description provided for @roomSentTitle.
  ///
  /// In tr, this message translates to:
  /// **'Tahminin gönderildi'**
  String get roomSentTitle;

  /// No description provided for @roomTimeUpBody.
  ///
  /// In tr, this message translates to:
  /// **'Bu tur tahmin göndermedin'**
  String get roomTimeUpBody;

  /// No description provided for @roomLeftToGuess.
  ///
  /// In tr, this message translates to:
  /// **'{count, select, 1{Bir kişi kaldı} 2{İki kişi kaldı} 3{Üç kişi kaldı} 4{Dört kişi kaldı} 5{Beş kişi kaldı} 6{Altı kişi kaldı} 7{Yedi kişi kaldı} 8{Sekiz kişi kaldı} 9{Dokuz kişi kaldı} other{{count} kişi kaldı}}'**
  String roomLeftToGuess(String count);

  /// No description provided for @roomAnswerAfter.
  ///
  /// In tr, this message translates to:
  /// **'Cevap onlardan sonra'**
  String get roomAnswerAfter;

  /// No description provided for @roomThinking.
  ///
  /// In tr, this message translates to:
  /// **'düşünüyor'**
  String get roomThinking;

  /// No description provided for @roomNoConnection.
  ///
  /// In tr, this message translates to:
  /// **'bağlantı yok'**
  String get roomNoConnection;

  /// No description provided for @roomResultComing.
  ///
  /// In tr, this message translates to:
  /// **'Sonuç geliyor'**
  String get roomResultComing;

  /// No description provided for @roomNext.
  ///
  /// In tr, this message translates to:
  /// **'Sıradaki'**
  String get roomNext;

  /// No description provided for @roomNextFinish.
  ///
  /// In tr, this message translates to:
  /// **'Bitiş'**
  String get roomNextFinish;

  /// No description provided for @roomNextSemantic.
  ///
  /// In tr, this message translates to:
  /// **'{label}: {seconds} saniye'**
  String roomNextSemantic(String label, int seconds);

  /// No description provided for @roomClosestOne.
  ///
  /// In tr, this message translates to:
  /// **'En yakın: {name}, {km} km'**
  String roomClosestOne(String name, String km);

  /// No description provided for @roomClosestTwo.
  ///
  /// In tr, this message translates to:
  /// **'En yakın: {first} ve {second}, {km} km'**
  String roomClosestTwo(String first, String second, String km);

  /// No description provided for @roomClosestMany.
  ///
  /// In tr, this message translates to:
  /// **'En yakın: {count} kişi, {km} km'**
  String roomClosestMany(int count, String km);

  /// No description provided for @roomNobodyGuessed.
  ///
  /// In tr, this message translates to:
  /// **'Bu turda kimse tahmin etmedi'**
  String get roomNobodyGuessed;

  /// No description provided for @roomRoundPoints.
  ///
  /// In tr, this message translates to:
  /// **'Bu tur {points} puan aldın'**
  String roomRoundPoints(String points);

  /// No description provided for @roomRoundNoPoints.
  ///
  /// In tr, this message translates to:
  /// **'Bu tur puan alamadın'**
  String get roomRoundNoPoints;

  /// No description provided for @roomPlaceNumber.
  ///
  /// In tr, this message translates to:
  /// **'{rank}.'**
  String roomPlaceNumber(int rank);

  /// No description provided for @roomPlaceSemantic.
  ///
  /// In tr, this message translates to:
  /// **'Sıralamadaki yerin: {rank}'**
  String roomPlaceSemantic(int rank);

  /// No description provided for @roomRanking.
  ///
  /// In tr, this message translates to:
  /// **'Sıralama'**
  String get roomRanking;

  /// No description provided for @roomTotal.
  ///
  /// In tr, this message translates to:
  /// **'Toplam'**
  String get roomTotal;

  /// No description provided for @roomThisRoundSmall.
  ///
  /// In tr, this message translates to:
  /// **'bu tur'**
  String get roomThisRoundSmall;

  /// No description provided for @roomGone.
  ///
  /// In tr, this message translates to:
  /// **'Ayrıldı'**
  String get roomGone;

  /// No description provided for @roomNoAnswer.
  ///
  /// In tr, this message translates to:
  /// **'Cevap gösterilemiyor'**
  String get roomNoAnswer;

  /// No description provided for @roomSkip.
  ///
  /// In tr, this message translates to:
  /// **'Şimdi geç'**
  String get roomSkip;

  /// No description provided for @roomMovedUp.
  ///
  /// In tr, this message translates to:
  /// **'{count} sıra yükseldi'**
  String roomMovedUp(int count);

  /// No description provided for @roomMovedDown.
  ///
  /// In tr, this message translates to:
  /// **'{count} sıra düştü'**
  String roomMovedDown(int count);

  /// No description provided for @roomMovedNone.
  ///
  /// In tr, this message translates to:
  /// **'yeri aynı'**
  String get roomMovedNone;

  /// No description provided for @roomRowSemantic.
  ///
  /// In tr, this message translates to:
  /// **'{rank}. {name}, bu tur {gained} puan, toplam {total} puan'**
  String roomRowSemantic(int rank, String name, String gained, String total);

  /// No description provided for @roomFinalSemantic.
  ///
  /// In tr, this message translates to:
  /// **'{rank}. {name}, {total} puan'**
  String roomFinalSemantic(int rank, String name, String total);

  /// No description provided for @roomResultMapSemantic.
  ///
  /// In tr, this message translates to:
  /// **'Sonuç haritası: doğru yer ve herkesin tahmini'**
  String get roomResultMapSemantic;

  /// No description provided for @roomWinner.
  ///
  /// In tr, this message translates to:
  /// **'Kazanan {name}!'**
  String roomWinner(String name);

  /// No description provided for @roomWinnersTwo.
  ///
  /// In tr, this message translates to:
  /// **'Kazananlar {first} ve {second}!'**
  String roomWinnersTwo(String first, String second);

  /// No description provided for @roomTie.
  ///
  /// In tr, this message translates to:
  /// **'Berabere!'**
  String get roomTie;

  /// No description provided for @roomRounds.
  ///
  /// In tr, this message translates to:
  /// **'Tur tur'**
  String get roomRounds;

  /// No description provided for @roomShareResult.
  ///
  /// In tr, this message translates to:
  /// **'Sonucu paylaş'**
  String get roomShareResult;

  /// No description provided for @roomShareHeading.
  ///
  /// In tr, this message translates to:
  /// **'PastPin · Arkadaşlarla'**
  String get roomShareHeading;

  /// No description provided for @roomStories.
  ///
  /// In tr, this message translates to:
  /// **'Fotoğrafların hikâyesi'**
  String get roomStories;

  /// No description provided for @roomNoStory.
  ///
  /// In tr, this message translates to:
  /// **'Bu fotoğrafın hikâyesi yok'**
  String get roomNoStory;

  /// No description provided for @roomPlayAgain.
  ///
  /// In tr, this message translates to:
  /// **'Tekrar oyna'**
  String get roomPlayAgain;

  /// No description provided for @roomPlayAgainWait.
  ///
  /// In tr, this message translates to:
  /// **'{name} tekrar başlatınca lobiye döneceksin'**
  String roomPlayAgainWait(String name);

  /// No description provided for @roomOwnerAway.
  ///
  /// In tr, this message translates to:
  /// **'Oda sahibi bekleniyor'**
  String get roomOwnerAway;

  /// No description provided for @roomTitleTimeTraveler.
  ///
  /// In tr, this message translates to:
  /// **'Zaman Yolcusu'**
  String get roomTitleTimeTraveler;

  /// No description provided for @roomTitleTimeTravelerWhy.
  ///
  /// In tr, this message translates to:
  /// **'Yılda en çok puan'**
  String get roomTitleTimeTravelerWhy;

  /// No description provided for @roomTitleCompass.
  ///
  /// In tr, this message translates to:
  /// **'Pusula'**
  String get roomTitleCompass;

  /// No description provided for @roomTitleCompassWhy.
  ///
  /// In tr, this message translates to:
  /// **'Konumda en çok puan'**
  String get roomTitleCompassWhy;

  /// No description provided for @roomTitleSharpshooter.
  ///
  /// In tr, this message translates to:
  /// **'Keskin Nişancı'**
  String get roomTitleSharpshooter;

  /// No description provided for @roomTitleSharpshooterWhy.
  ///
  /// In tr, this message translates to:
  /// **'Tek turda en yakın tahmin'**
  String get roomTitleSharpshooterWhy;

  /// No description provided for @roomTitleLightning.
  ///
  /// In tr, this message translates to:
  /// **'Şimşek'**
  String get roomTitleLightning;

  /// No description provided for @roomTitleLightningWhy.
  ///
  /// In tr, this message translates to:
  /// **'En hızlı tahminler'**
  String get roomTitleLightningWhy;

  /// No description provided for @roomTitleComeback.
  ///
  /// In tr, this message translates to:
  /// **'Geri Dönüş'**
  String get roomTitleComeback;

  /// No description provided for @roomTitleComebackWhy.
  ///
  /// In tr, this message translates to:
  /// **'En çok sıra atlayan'**
  String get roomTitleComebackWhy;

  /// No description provided for @roomTitleSteady.
  ///
  /// In tr, this message translates to:
  /// **'İstikrarlı'**
  String get roomTitleSteady;

  /// No description provided for @roomTitleSteadyWhy.
  ///
  /// In tr, this message translates to:
  /// **'Turları birbirine en yakın'**
  String get roomTitleSteadyWhy;

  /// No description provided for @roomLeaveGameTitle.
  ///
  /// In tr, this message translates to:
  /// **'Oyundan ayrılmak istiyor musun?'**
  String get roomLeaveGameTitle;

  /// No description provided for @roomLeaveGameBody.
  ///
  /// In tr, this message translates to:
  /// **'Oyun bitmeden geri dönemezsin. Puanın sıralamada kalır.'**
  String get roomLeaveGameBody;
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
