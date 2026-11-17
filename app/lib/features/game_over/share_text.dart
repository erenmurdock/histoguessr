/// Pure logic of the Game Over share text (A5.5). No Flutter imports.
library;

/// Square emoji of a part score (year or location, max 5.000), same
/// thresholds as the score card squares (`AppColors.scoreLevelColor`).
String squareEmoji(int score) {
  if (score >= 4000) return '🟧';
  if (score >= 2500) return '🟨';
  if (score >= 1000) return '🟫';
  return '⬛';
}

/// "Year 🟧🟧🟫⬛🟧".
String squareRow(String label, List<int> scores) =>
    '$label ${scores.map(squareEmoji).join()}';

/// The text copied / shared. Contains no answer: only the mode or date, the
/// total and the squares.
///
/// [heading] is e.g. "HistoGuessr · Günlük · 17 Kasım"; [totalText] the already
/// formatted total ("33.841") and [maxText] the maximum ("50.000").
String buildShareText({
  required String heading,
  required String totalText,
  required String maxText,
  required String yearLabel,
  required String locationLabel,
  required List<int> yearScores,
  required List<int> locationScores,
  required String siteName,
}) => [
  heading,
  '$totalText / $maxText',
  squareRow(yearLabel, yearScores),
  squareRow(locationLabel, locationScores),
  siteName,
].join('\n');
