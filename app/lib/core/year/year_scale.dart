/// Pure year logic for the year slider (A5.1). No Flutter imports.
///
/// Years are astronomical integers, same as the database: 0 = 1 BC,
/// -1 = 2 BC, 1 = 1 AD. "AD 0" never exists on screen.
library;

/// Era of a displayed year.
enum YearEra { bc, ad }

/// A year split for display: era plus the number shown next to it.
class DisplayYear {
  const DisplayYear(this.era, this.number);

  final YearEra era;
  final int number;

  @override
  bool operator ==(Object other) =>
      other is DisplayYear && other.era == era && other.number == number;

  @override
  int get hashCode => Object.hash(era, number);

  @override
  String toString() => 'DisplayYear($era, $number)';
}

/// Splits an astronomical [year] into era and number: year <= 0 is BC with
/// number `1 - year`, year >= 1 is AD with number `year`.
DisplayYear displayYear(int year) => year <= 0
    ? DisplayYear(YearEra.bc, 1 - year)
    : DisplayYear(YearEra.ad, year);

/// No-break space: an era label never leaves its number.
const String yearNbsp = '\u00A0';

/// Year picker text ("MÖ 3000", "MS 1909"): the era label is always shown.
/// No thousands separator, ever. Only the year slider/picker uses this; every
/// other place uses [formatYear].
String formatYearWithEra(
  int year, {
  required String bcLabel,
  required String adLabel,
}) {
  final d = displayYear(year);
  return '${d.era == YearEra.bc ? bcLabel : adLabel} ${d.number}';
}

/// Year text outside the picker (A12.3): 1000 and later without an era
/// ("1907"), 1–999 "MS 79", BC "MÖ 438". The era label and the number are
/// joined by a no-break space. No thousands separator, ever.
String formatYear(
  int year, {
  required String bcLabel,
  required String adLabel,
}) {
  if (year >= 1000) return '$year';
  final d = displayYear(year);
  return '${d.era == YearEra.bc ? bcLabel : adLabel}$yearNbsp${d.number}';
}

/// A year range (A12.3): one year when [min] == [max]; one era label for a
/// range inside one era ("1870–1879", "MS 79–90", "MS 900–1100",
/// "MÖ 438–433"); both labels when the era changes ("MÖ 20 – MS 15").
/// Spaces are no-break spaces; a break after the dash is prevented by the
/// layout (the range is laid out as one unbreakable piece, see
/// `PlaceYearText`).
String formatYearRange(
  int min,
  int max, {
  required String bcLabel,
  required String adLabel,
}) {
  if (min == max) return formatYear(min, bcLabel: bcLabel, adLabel: adLabel);
  final a = displayYear(min);
  final b = displayYear(max);
  if (a.era != b.era) {
    final from = formatYear(min, bcLabel: bcLabel, adLabel: adLabel);
    final to = formatYear(max, bcLabel: bcLabel, adLabel: adLabel);
    return '$from$yearNbsp–$yearNbsp$to';
  }
  final numbers = '${a.number}–${b.number}';
  if (a.era == YearEra.ad && min >= 1000) return numbers;
  final label = a.era == YearEra.bc ? bcLabel : adLabel;
  return '$label$yearNbsp$numbers';
}

/// Non-uniform mapping between slider positions (0..1000) and years.
class YearScale {
  /// [maxYear] is the upper bound (normally the current year); it must be
  /// greater than 1900 so the last segment stays increasing.
  YearScale(this.maxYear)
    : assert(maxYear > _breakYears[3], 'maxYear must be after 1900');

  /// Upper bound taken from an injectable clock.
  factory YearScale.forClock([DateTime Function()? now]) =>
      YearScale((now ?? DateTime.now)().year);

  static const int minYear = -2999; // 3000 BC
  static const double minPosition = 0;
  static const double maxPosition = 1000;

  /// Slider positions of the segment boundaries and the labels under them.
  static const List<double> breakPositions = [0, 200, 450, 700, 1000];

  static const List<int> _breakYears = [minYear, 0, 1500, 1900];

  final int maxYear;

  /// Years at the boundary positions: 3000 BC, 0, 1500, 1900, [maxYear].
  List<int> get breakYears => [..._breakYears, maxYear];

  int clampYear(int year) => year < minYear
      ? minYear
      : year > maxYear
      ? maxYear
      : year;

  /// Moves [year] by [delta] and clamps to the range.
  int stepYear(int year, int delta) => clampYear(year + delta);

  /// Slider position (0..1000) to year; monotonic, rounded, clamped.
  int positionToYear(double position) {
    final p = position.clamp(minPosition, maxPosition);
    final years = breakYears;
    for (var i = 0; i < 4; i++) {
      final p0 = breakPositions[i];
      final p1 = breakPositions[i + 1];
      if (p <= p1) {
        final t = (p - p0) / (p1 - p0);
        return clampYear((years[i] + t * (years[i + 1] - years[i])).round());
      }
    }
    return maxYear;
  }

  /// Year to slider position (0..1000); inverse of [positionToYear].
  double yearToPosition(int year) {
    final y = clampYear(year);
    final years = breakYears;
    for (var i = 0; i < 4; i++) {
      final y0 = years[i];
      final y1 = years[i + 1];
      if (y <= y1) {
        final t = (y - y0) / (y1 - y0);
        return breakPositions[i] +
            t * (breakPositions[i + 1] - breakPositions[i]);
      }
    }
    return maxPosition;
  }
}
