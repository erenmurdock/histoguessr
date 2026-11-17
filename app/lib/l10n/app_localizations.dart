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

  /// No description provided for @guessSelectionLabel.
  ///
  /// In tr, this message translates to:
  /// **'Seçimin:'**
  String get guessSelectionLabel;

  /// No description provided for @guessSelectionNoPin.
  ///
  /// In tr, this message translates to:
  /// **'iğne bırakılmadı'**
  String get guessSelectionNoPin;

  /// No description provided for @guessResultTitle.
  ///
  /// In tr, this message translates to:
  /// **'Tur sonucu'**
  String get guessResultTitle;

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

  /// No description provided for @guessResultRoundScore.
  ///
  /// In tr, this message translates to:
  /// **'Tur puanı'**
  String get guessResultRoundScore;

  /// No description provided for @guessResultYear.
  ///
  /// In tr, this message translates to:
  /// **'Yıl'**
  String get guessResultYear;

  /// No description provided for @guessResultLocation.
  ///
  /// In tr, this message translates to:
  /// **'Konum'**
  String get guessResultLocation;

  /// No description provided for @guessResultHintPenalty.
  ///
  /// In tr, this message translates to:
  /// **'İpucu cezası'**
  String get guessResultHintPenalty;

  /// No description provided for @guessResultCorrectYear.
  ///
  /// In tr, this message translates to:
  /// **'Doğru yıl: {range}'**
  String guessResultCorrectYear(String range);

  /// No description provided for @guessResultDistance.
  ///
  /// In tr, this message translates to:
  /// **'Uzaklık: {km} km'**
  String guessResultDistance(String km);

  /// No description provided for @guessNextRound.
  ///
  /// In tr, this message translates to:
  /// **'Sonraki tur'**
  String get guessNextRound;

  /// No description provided for @guessFinish.
  ///
  /// In tr, this message translates to:
  /// **'Oyunu bitir'**
  String get guessFinish;

  /// No description provided for @guessFinishedTitle.
  ///
  /// In tr, this message translates to:
  /// **'Oyun bitti'**
  String get guessFinishedTitle;

  /// No description provided for @guessFinishedBody.
  ///
  /// In tr, this message translates to:
  /// **'Toplam puan: {score}'**
  String guessFinishedBody(String score);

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
