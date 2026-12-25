import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/year/timeline_layout.dart';

/// Margins and label placement rules of the result timeline (A5.4 fix).
void main() {
  void expectMarkersInside(TimelineLayout t) {
    final ratios = <double>[
      ?t.guessRatio,
      t.answerRatio,
      ?t.bandStartRatio,
      ?t.bandEndRatio,
    ];
    for (final r in ratios) {
      expect(r, greaterThanOrEqualTo(TimelineLayout.minEdgeShare - 1e-9));
      expect(r, lessThanOrEqualTo(1 - TimelineLayout.minEdgeShare + 1e-9));
    }
  }

  group('margins: every marker keeps >= 12 % free at both ends', () {
    final cases = <String, (int?, int, int)>{
      'difference 0': (1905, 1905, 1905),
      'difference 1': (1904, 1905, 1905),
      'difference 3': (1902, 1905, 1905),
      'difference 1000': (905, 1905, 1905),
      'guess after the answer': (1910, 1905, 1905),
      'BC to AD': (-500, 100, 100),
      'BC only': (-500, -330, -330),
      'range with guess inside': (1905, 1900, 1910),
      'range, guess far before': (1500, 1900, 1930),
      'no guess': (null, 1905, 1905),
      'no guess, range': (null, 1900, 1950),
      'huge': (-2900, 2000, 2000),
    };
    cases.forEach((name, c) {
      test(name, () {
        final t = TimelineLayout.compute(
          guessYear: c.$1,
          answerMin: c.$2,
          answerMax: c.$3,
        );
        expectMarkersInside(t);
        expect(t.axisMax, greaterThan(t.axisMin));
      });
    });
  });

  group('the axis never passes the current year (A12.4b)', () {
    for (final c in <(int?, int, int)>[
      (-500, 1990, 1990),
      (1900, 1990, 1990),
      (1990, 1990, 1990),
      (2026, 1990, 1990),
      (null, 1980, 2026),
      (-2999, 2024, 2024),
    ]) {
      test('$c', () {
        final t = TimelineLayout.compute(
          guessYear: c.$1,
          answerMin: c.$2,
          answerMax: c.$3,
          maxYear: 2026,
        );
        expect(t.axisMax, inInclusiveRange(c.$3, 2026));
        expect(t.axisMin, lessThan(c.$2));
        expect(t.answerRatio, inInclusiveRange(0, 1));
        final low = [t.answerRatio, ?t.guessRatio, ?t.bandStartRatio];
        for (final r in low) {
          expect(r, greaterThanOrEqualTo(TimelineLayout.minEdgeShare - 1e-9));
        }
      });
    }

    test('an old answer keeps its round end', () {
      TimelineLayout at(int? max) => TimelineLayout.compute(
        guessYear: 1800,
        answerMin: 1850,
        answerMax: 1850,
        maxYear: max,
      );
      expect(at(2026).axisMax, at(null).axisMax);
      expect(at(2026).axisMin, at(null).axisMin);
    });
  });

  group('padding and round ends', () {
    test('padding >= 30 % of the distance on both sides', () {
      final t = TimelineLayout.compute(
        guessYear: 1800,
        answerMin: 1900,
        answerMax: 1900,
      );
      expect(1800 - t.axisMin, greaterThanOrEqualTo(30));
      expect(t.axisMax - 1900, greaterThanOrEqualTo(30));
    });

    test('exact hit still gets a readable axis (min padding)', () {
      final t = TimelineLayout.compute(
        guessYear: 1905,
        answerMin: 1905,
        answerMax: 1905,
      );
      expect(1905 - t.axisMin, greaterThanOrEqualTo(5));
      expect(t.axisMax - 1905, greaterThanOrEqualTo(5));
      expect(t.exact, isTrue);
    });

    test('ends are round years of the step', () {
      for (final d in [1, 3, 1000]) {
        final t = TimelineLayout.compute(
          guessYear: 1905 - d,
          answerMin: 1905,
          answerMax: 1905,
        );
        final width = t.axisMax - t.axisMin;
        // both ends are multiples of the same round step (1/5/10/25/...)
        const steps = [1, 5, 10, 25, 50, 100, 250, 500, 1000, 2500];
        expect(
          steps.any(
            (s) => t.axisMin % s == 0 && t.axisMax % s == 0 && width >= s,
          ),
          isTrue,
        );
        expect(t.axisMin % 5 == 0 || width < 10, isTrue);
      }
    });

    test('exact is false for a different year, a range or no guess', () {
      expect(
        TimelineLayout.compute(
          guessYear: 1904,
          answerMin: 1905,
          answerMax: 1905,
        ).exact,
        isFalse,
      );
      expect(
        TimelineLayout.compute(
          guessYear: 1905,
          answerMin: 1900,
          answerMax: 1910,
        ).exact,
        isFalse,
      );
      expect(
        TimelineLayout.compute(answerMin: 1905, answerMax: 1905).exact,
        isFalse,
      );
    });
  });

  group('placeMarkerLabels', () {
    test('apart labels stay centred on their markers', () {
      final s = placeMarkerLabels(
        axisWidth: 340,
        centers: [100, 240],
        widths: [60, 60],
      );
      expect(s[0].left, 70);
      expect(s[1].left, 210);
    });

    test('close labels are pushed apart symmetrically, gap kept', () {
      final s = placeMarkerLabels(
        axisWidth: 340,
        centers: [160, 170],
        widths: [60, 60],
        gap: 6,
      );
      expect(s[1].left - s[0].right, closeTo(6, 1e-9));
      expect(
        (s[0].left + s[0].width / 2) + (s[1].left + s[1].width / 2),
        closeTo(330, 1e-9),
      ); // symmetric around the pair's middle
    });

    test('labels never leave 0..axisWidth', () {
      final s = placeMarkerLabels(
        axisWidth: 340,
        centers: [5, 20],
        widths: [60, 60],
      );
      expect(s[0].left, greaterThanOrEqualTo(0));
      expect(s[1].right, lessThanOrEqualTo(340));
      expect(s[0].overlaps(s[1]), isFalse);

      final r = placeMarkerLabels(
        axisWidth: 340,
        centers: [320, 336],
        widths: [60, 60],
      );
      expect(r[1].right, lessThanOrEqualTo(340));
      expect(r[0].left, greaterThanOrEqualTo(0));
      expect(r[0].overlaps(r[1]), isFalse);
    });

    test('a single label is clamped', () {
      final s = placeMarkerLabels(axisWidth: 100, centers: [2], widths: [60]);
      expect(s.single.left, 0);
    });
  });
}
