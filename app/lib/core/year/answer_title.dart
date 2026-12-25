/// Answer titles that already end with the answer's year (A12.3).
///
/// Some titles are written as "Rio de Janeiro'da açık tramvay, 1962"; the
/// screens show the year beside the title in their own format, so the year
/// at the end of the title is dropped (with the comma before it) when it is
/// the answer's year or range. A year in the middle of a title, or a year
/// that is not the answer's, stays. When the title itself names the answer's
/// year ("1889 Paris Dünya Fuarı'nda Eyfel Kulesi"), the screens do not write
/// it a second time ([titleNamesAnswerYear], A12.5).
library;

/// [title] without a trailing `, 1962` / `, 1870–1879` / ` (1962)` that
/// matches the answer [yearMin]..[yearMax] (astronomical years: 0 = 1 BC).
/// Years may carry an era word before or after them (MÖ, M.Ö., MS, M.S.,
/// BC, BCE, AD, CE). A single year counts when it lies in the answer range;
/// a range counts when it lies inside it. The title is never emptied.
String stripAnswerYear(String title, int yearMin, int yearMax) {
  final trimmed = title.trimRight();
  for (final pattern in [_commaTail, _parenTail]) {
    final m = pattern.firstMatch(trimmed);
    if (m == null) continue;
    final span = _parseSpan(m.group(1)!);
    if (span == null) continue;
    final (a, b) = span;
    if (a < yearMin || b > yearMax || a > b) continue;
    final rest = trimmed.substring(0, m.start).trimRight();
    if (rest.isEmpty) return title;
    return rest;
  }
  return title;
}

/// true when [title] (after [stripAnswerYear]) already names the answer's
/// year, so the screens do not write it a second time:
///
/// * it ends with exactly the answer's year or range ("Bastille Günü, 14
///   Temmuz 1944", "Paris 1870–1879"), or
/// * a single-year answer from 1000 on stands anywhere in it as a number of
///   its own ("1889 Paris Dünya Fuarı", "1889'da Paris"; not "18890", not one
///   end of a range, not "MÖ 1889"). Smaller numbers are more often a day or
///   a count than a year, so they only count at the end.
bool titleNamesAnswerYear(String title, int yearMin, int yearMax) {
  if (_endsWithAnswerYear(title, yearMin, yearMax)) return true;
  if (yearMin != yearMax || yearMin < 1000) return false;
  return RegExp(
    '(?<!\\d)(?<!\\d$_dash)(?<!$_bcBefore)$yearMin'
    '(?!\\d)(?!$_dash\\d)(?!$_bcAfter)',
    unicode: true,
  ).hasMatch(title);
}

bool _endsWithAnswerYear(String title, int yearMin, int yearMax) {
  final m = _plainTail.firstMatch(title.trimRight());
  if (m == null) return false;
  final span = _parseSpan(m.group(1)!);
  return span != null && span.$1 == yearMin && span.$2 == yearMax;
}

const String _era = r'(?:M\.?\s?Ö\.?|M\.?\s?S\.?|BCE|BC|AD|CE)';
const String _bcBefore = r'(?:M\.?\s?Ö\.?|BCE|BC)\s*';
const String _bcAfter = r'\s*(?:M\.?\s?Ö\.?|BCE|BC)';
const String _year = '(?:$_era\\s*)?\\d{1,4}(?:\\s*$_era)?';
const String _dash = r'\s*[-–—]\s*';
const String _span = '($_year(?:$_dash$_year)?)';

final RegExp _commaTail = RegExp(',\\s*$_span\\.?\$', unicode: true);
final RegExp _parenTail = RegExp('\\s*\\(\\s*$_span\\s*\\)\$', unicode: true);

final RegExp _plainTail = RegExp('(?:^|\\s)$_span\\.?\$', unicode: true);

final RegExp _yearToken = RegExp(
  '^(?:($_era)\\s*)?(\\d{1,4})(?:\\s*($_era))?\$',
  unicode: true,
);

bool _isBc(String era) {
  final e = era.replaceAll(RegExp(r'[\s.]'), '').toUpperCase();
  return e == 'MÖ' || e == 'BC' || e == 'BCE';
}

/// (first, last) astronomical years of "1962", "1870–1879", "MÖ 438–433",
/// "MÖ 20 – MS 15"; null if it does not read as years.
(int, int)? _parseSpan(String text) {
  final parts = text.split(RegExp(_dash));
  if (parts.isEmpty || parts.length > 2) return null;
  final parsed = <(int, String?)>[];
  for (final p in parts) {
    final m = _yearToken.firstMatch(p.trim());
    if (m == null) return null;
    final era = m.group(1) ?? m.group(3);
    parsed.add((int.parse(m.group(2)!), era));
  }
  int astro(int n, bool bc) => bc ? 1 - n : n;
  if (parsed.length == 1) {
    final (n, era) = parsed.single;
    final y = astro(n, era != null && _isBc(era));
    return (y, y);
  }
  final (n1, e1) = parsed[0];
  final (n2, e2) = parsed[1];
  // "MÖ 438–433": the second year takes the first one's era; "1870–79" is
  // not read (shortened years are rare and ambiguous).
  final bc1 = e1 != null && _isBc(e1);
  final bc2 = e2 != null ? _isBc(e2) : bc1;
  return (astro(n1, bc1), astro(n2, bc2));
}
