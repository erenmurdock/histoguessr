import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/year/timeline_layout.dart';

TimelineLayout layout(int? guess, int min, [int? max]) =>
    TimelineLayout.compute(
      guessYear: guess,
      answerMin: min,
      answerMax: max ?? min,
    );

YearVerdict verdict(int? guess, int min, [int? max]) => YearVerdict.compute(
  guessYear: guess,
  answerMin: min,
  answerMax: max ?? min,
);

void main() {
  group('TimelineLayout', () {
    test('axis covers both years with margin, round ends', () {
      final t = layout(1902, 1905);
      expect(t.axisMin, lessThan(1902));
      expect(t.axisMax, greaterThan(1905));
      expect(t.guessRatio, inInclusiveRange(0, 1));
      expect(t.guessRatio!, lessThan(t.answerRatio));
    });

    test('padding is at least 30 % of the distance on both sides', () {
      final t = layout(1800, 1900);
      expect(1800 - t.axisMin, greaterThanOrEqualTo(30));
      expect(t.axisMax - 1900, greaterThanOrEqualTo(30));
      expect(t.axisMin % 50, 0);
      expect(t.axisMax % 50, 0);
    });

    test('guess after the answer: padding on both sides too', () {
      final t = layout(2000, 1900);
      expect(1900 - t.axisMin, greaterThanOrEqualTo(30));
      expect(t.axisMax - 2000, greaterThanOrEqualTo(30));
    });

    test('ratios follow years linearly', () {
      final t = layout(1900, 1950);
      final span = (t.axisMax - t.axisMin).toDouble();
      expect(t.guessRatio, closeTo((1900 - t.axisMin) / span, 1e-9));
      expect(t.answerRatio, closeTo((1950 - t.axisMin) / span, 1e-9));
    });

    test('BC years', () {
      final t = layout(-500, -330);
      expect(t.axisMin, lessThan(-500));
      expect(t.axisMax, greaterThan(-330));
      expect(t.guessRatio!, lessThan(t.answerRatio));
    });

    test('exact hit: same position, valid axis', () {
      final t = layout(1905, 1905);
      expect(t.guessRatio, t.answerRatio);
      expect(t.axisMax, greaterThan(t.axisMin));
    });

    test('answer range gives a band; single year does not', () {
      final range = layout(1920, 1900, 1910);
      expect(range.bandStartRatio, isNotNull);
      expect(range.bandEndRatio!, greaterThan(range.bandStartRatio!));
      final single = layout(1920, 1900);
      expect(single.bandStartRatio, isNull);
      expect(single.bandEndRatio, isNull);
    });

    test('guess inside the range: everything inside the axis', () {
      final t = layout(1905, 1900, 1910);
      expect(t.guessRatio, inInclusiveRange(0, 1));
      expect(t.bandStartRatio, inInclusiveRange(0, 1));
      expect(t.axisMin, lessThan(1900));
      expect(t.axisMax, greaterThan(1910));
    });

    test('no guess: only the answer', () {
      final t = layout(null, 1905);
      expect(t.guessRatio, isNull);
      expect(t.answerRatio, inInclusiveRange(0, 1));
      expect(t.axisMax, greaterThan(t.axisMin));
    });

    test('huge distances use big round steps', () {
      final t = layout(-2500, 1900);
      expect(t.axisMin, lessThanOrEqualTo(-2500));
      expect(t.axisMax, greaterThanOrEqualTo(1900));
      expect(t.axisMin % 500, 0);
    });
  });

  group('YearVerdict', () {
    test('exact', () {
      expect(verdict(1905, 1905).kind, YearVerdictKind.exact);
    });

    test('in range', () {
      expect(verdict(1907, 1905, 1910).kind, YearVerdictKind.inRange);
    });

    test('off by n years, before and after, from the range edge', () {
      final before = verdict(1902, 1905);
      expect(before.kind, YearVerdictKind.off);
      expect(before.years, 3);
      expect(verdict(1915, 1905, 1910).years, 5);
    });

    test('BC years', () {
      expect(verdict(-330, -332).years, 2);
    });

    test('no guess', () {
      expect(verdict(null, 1905).kind, YearVerdictKind.none);
    });

    test('recent period note from 1800 (middle of the range)', () {
      expect(verdict(1, 1800).recentPeriod, isTrue);
      expect(verdict(1, 1799).recentPeriod, isFalse);
      expect(verdict(1, 1790, 1810).recentPeriod, isTrue);
    });
  });
}
