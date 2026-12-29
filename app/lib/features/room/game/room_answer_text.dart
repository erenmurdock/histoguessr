import '../../../core/api/models/guess_models.dart';
import '../../../core/year/answer_title.dart';
import '../../../core/year/year_scale.dart';
import '../../../l10n/app_localizations.dart';

/// The answer of a round as it is written on the result and finish pages.
class RoomAnswerText {
  const RoomAnswerText._({
    required this.title,
    required this.years,
    required this.place,
    required this.source,
    required this.license,
  });

  factory RoomAnswerText.of(
    AppLocalizations l,
    String languageCode,
    RoundAnswer a,
  ) {
    final place = a.locationLabelFor(languageCode);
    final raw =
        (languageCode == 'tr' ? a.resultTitleTr : a.resultTitleEn) ?? '';
    final title = stripAnswerYear(raw, a.yearMin, a.yearMax);
    String? filled(String? text) =>
        text == null || text.trim().isEmpty ? null : text.trim();
    final author = filled(a.author), license = filled(a.license);
    return RoomAnswerText._(
      title: title.trim().isEmpty ? place ?? '' : title,
      years: titleNamesAnswerYear(title, a.yearMin, a.yearMax)
          ? null
          : formatYearRange(
              a.yearMin,
              a.yearMax,
              bcLabel: l.eraBc,
              adLabel: l.eraAd,
            ),
      place: place,
      source: author == null && license == null
          ? null
          : l.guessSourceCredit(author ?? license!),
      license: author == null ? null : license,
    );
  }

  final String title;

  /// Null when the title already names the year.
  final String? years;
  final String? place;

  /// Who to thank ("Source: ..."), and the licence when both are known.
  final String? source;
  final String? license;

  String? get credit => source == null ? null : [source!, ?license].join(' · ');

  /// "Berlin Wall · 1989".
  String get line => [if (title.isNotEmpty) title, ?years].join(' ·\u00A0');
}
