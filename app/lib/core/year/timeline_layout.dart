import 'dart:math' as math;

/// Layout of the result timeline (A5.4): axis ends and marker positions as
/// 0..1 ratios. Pure, no Flutter.
///
/// The axis covers the guess and the whole answer (range), padded by at least
/// 30 % of the guess-to-answer distance (and a minimum, so markers keep ≥ 12 % of the axis free at both ends), and its ends
/// are rounded outward to "round" years (1, 5, 10, 25, 50, 100, ...).
class TimelineLayout {
  const TimelineLayout._({
    required this.axisMin,
    required this.axisMax,
    required this.guessRatio,
    required this.answerRatio,
    required this.bandStartRatio,
    required this.bandEndRatio,
    required this.exact,
  });

  /// Astronomical years at the left and right end of the axis.
  final int axisMin;
  final int axisMax;

  /// Position of the guess marker; null = no guess (time ran out).
  final double? guessRatio;

  /// Position of the answer marker (middle of the answer range).
  final double answerRatio;

  /// Accepted-range band; both null when the answer is a single year.
  final double? bandStartRatio;
  final double? bandEndRatio;

  static const List<int> _steps = [1, 5, 10, 25, 50, 100, 250, 500, 1000, 2500];

  /// Padding on each side, at least: [_paddingShare] of the guess-to-answer
  /// distance, [_spanShare] of the width the markers/band take, and
  /// [_minPadding] years (so an exact hit still gets a readable axis).
  static const double _minPadding = 5;
  static const double _paddingShare = 0.3;
  static const double _spanShare = 0.2;

  /// Every marker (and the band) keeps at least this share of the axis free
  /// on both sides.
  static const double minEdgeShare = 0.12;

  /// True for a single-year answer that was guessed exactly: the guess marker
  /// sits under the actual one and only one label is shown.
  final bool exact;

  /// [answerMin] <= [answerMax]. [maxYear] (the current year) caps the right
  /// end: the axis never shows a year that has not come yet, so a marker near
  /// today may stand closer to that end than [minEdgeShare].
  factory TimelineLayout.compute({
    int? guessYear,
    required int answerMin,
    required int answerMax,
    int? maxYear,
  }) {
    assert(answerMin <= answerMax);
    final answerMid = (answerMin + answerMax) / 2;
    final guess = guessYear;

    var lo = answerMin.toDouble();
    var hi = answerMax.toDouble();
    var distance = 0.0;
    if (guess != null) {
      lo = math.min(lo, guess.toDouble());
      hi = math.max(hi, guess.toDouble());
      distance = (guess - answerMid).abs();
    }
    final span = hi - lo;
    var padding = math.max(
      _minPadding,
      math.max(distance * _paddingShare, span * _spanShare),
    );

    late int axisMin;
    late int axisMax;
    for (var i = 0; i < 60; i++) {
      final total = span + 2 * padding;
      final step = _steps.firstWhere(
        (s) => s >= total / 6,
        orElse: () => _steps.last,
      );
      axisMin = ((lo - padding) / step).floor() * step;
      axisMax = ((hi + padding) / step).ceil() * step;
      if (axisMax <= axisMin) axisMax = axisMin + step;
      final capped = maxYear != null && axisMax > maxYear;
      if (capped) axisMax = math.max(maxYear, hi.ceil());
      final w = (axisMax - axisMin).toDouble();
      // Rounding outward can eat the share again: widen until it holds.
      if ((lo - axisMin) / w >= minEdgeShare &&
          (capped || (axisMax - hi) / w >= minEdgeShare)) {
        break;
      }
      padding = padding * 1.25 + 1;
    }

    final width = (axisMax - axisMin).toDouble();
    double ratio(num year) => ((year - axisMin) / width).clamp(0.0, 1.0);

    final hasBand = answerMin != answerMax;
    return TimelineLayout._(
      axisMin: axisMin,
      axisMax: axisMax,
      guessRatio: guess == null ? null : ratio(guess),
      answerRatio: ratio(answerMid),
      bandStartRatio: hasBand ? ratio(answerMin) : null,
      bandEndRatio: hasBand ? ratio(answerMax) : null,
      exact: guess != null && !hasBand && guess == answerMin,
    );
  }
}

/// A label's horizontal extent.
class LabelSpan {
  const LabelSpan(this.left, this.width);

  final double left;
  final double width;

  double get right => left + width;

  bool overlaps(LabelSpan other, {double gap = 0}) =>
      left < other.right + gap && other.left < right + gap;
}

/// Places the two marker labels (centred on [centers], widths [widths], both
/// in left-to-right marker order) inside `0..axisWidth`: each is centred on
/// its marker, clamped to the bounds; if they collide they are pushed apart
/// symmetrically (the marker points stay where they are), the overflow of one
/// at an edge moving to the other. When they cannot fit at all they keep the
/// closest legal positions.
List<LabelSpan> placeMarkerLabels({
  required double axisWidth,
  required List<double> centers,
  required List<double> widths,
  double gap = 6,
}) {
  assert(centers.length == widths.length && centers.length <= 2);
  double clampLeft(double c, double w) =>
      (c - w / 2).clamp(0.0, math.max(0.0, axisWidth - w)).toDouble();

  if (centers.length < 2) {
    return [
      for (var i = 0; i < centers.length; i++)
        LabelSpan(clampLeft(centers[i], widths[i]), widths[i]),
    ];
  }
  var l1 = clampLeft(centers[0], widths[0]);
  var l2 = clampLeft(centers[1], widths[1]);
  final need = l1 + widths[0] + gap - l2;
  if (need > 0) {
    l1 -= need / 2;
    l2 += need / 2;
    if (l1 < 0) {
      l2 += -l1;
      l1 = 0;
    }
    if (l2 + widths[1] > axisWidth) {
      l1 -= l2 + widths[1] - axisWidth;
      l2 = axisWidth - widths[1];
    }
    l1 = math.max(0.0, l1);
  }
  return [LabelSpan(l1, widths[0]), LabelSpan(l2, widths[1])];
}

/// How the guessed year compares with the answer.
enum YearVerdictKind {
  /// Single answer year and the guess equals it.
  exact,

  /// Answer is a range and the guess is inside it.
  inRange,

  /// The guess is [YearVerdict.years] years away from the answer (range).
  off,

  /// No guess (time ran out).
  none,
}

class YearVerdict {
  const YearVerdict(this.kind, {this.years = 0, this.recentPeriod = false});

  factory YearVerdict.compute({
    int? guessYear,
    required int answerMin,
    required int answerMax,
  }) {
    final recent = (answerMin + answerMax) / 2 >= recentFromYear;
    final guess = guessYear;
    if (guess == null) {
      return YearVerdict(YearVerdictKind.none, recentPeriod: recent);
    }
    final error = guess < answerMin
        ? answerMin - guess
        : (guess > answerMax ? guess - answerMax : 0);
    if (error == 0) {
      return YearVerdict(
        answerMin == answerMax
            ? YearVerdictKind.exact
            : YearVerdictKind.inRange,
        recentPeriod: recent,
      );
    }
    return YearVerdict(YearVerdictKind.off, years: error, recentPeriod: recent);
  }

  final YearVerdictKind kind;

  /// Distance to the answer range, > 0 only for [YearVerdictKind.off].
  final int years;

  /// Answer is 1800 or later: the "tolerance is narrower" note applies.
  final bool recentPeriod;

  static const int recentFromYear = 1800;
}
