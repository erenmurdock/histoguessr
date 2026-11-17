import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/year/year_scale.dart';

String _fmt(int y) => formatYear(y, bcLabel: 'MÖ', adLabel: 'MS');

void main() {
  group('formatYear', () {
    test('astronomical years, no AD 0, no thousands separator', () {
      expect(_fmt(-2999), 'MÖ 3000');
      expect(_fmt(0), 'MÖ 1');
      expect(_fmt(1), 'MS 1');
      expect(_fmt(-1), 'MÖ 2');
      expect(_fmt(1909), 'MS 1909');
      expect(_fmt(2026), 'MS 2026');
      expect(_fmt(-499), 'MÖ 500');
    });

    test('never produces year 0', () {
      for (var y = -3000; y <= 2100; y++) {
        expect(displayYear(y).number, greaterThanOrEqualTo(1));
        expect(_fmt(y), isNot(contains(' 0')));
      }
    });

    test('English labels', () {
      expect(formatYear(0, bcLabel: 'BC', adLabel: 'AD'), 'BC 1');
      expect(formatYear(1909, bcLabel: 'BC', adLabel: 'AD'), 'AD 1909');
    });
  });

  group('YearScale', () {
    final scale = YearScale(2026);

    test('boundary positions', () {
      expect(scale.positionToYear(0), -2999);
      expect(scale.positionToYear(200), 0);
      expect(scale.positionToYear(450), 1500);
      expect(scale.positionToYear(700), 1900);
      expect(scale.positionToYear(1000), 2026);
      expect(scale.breakYears, [-2999, 0, 1500, 1900, 2026]);
    });

    test('positions outside range are clamped', () {
      expect(scale.positionToYear(-50), -2999);
      expect(scale.positionToYear(5000), 2026);
    });

    test('monotonic over the whole slider', () {
      var previous = scale.positionToYear(0);
      for (var p = 0.0; p <= 1000; p += 0.25) {
        final y = scale.positionToYear(p);
        expect(y, greaterThanOrEqualTo(previous), reason: 'p=$p');
        previous = y;
      }
    });

    test('year -> position -> year round trips for every year', () {
      for (var y = YearScale.minYear; y <= 2026; y++) {
        expect(scale.positionToYear(scale.yearToPosition(y)), y);
      }
    });

    test('yearToPosition is monotonic and hits the boundaries', () {
      expect(scale.yearToPosition(-2999), 0);
      expect(scale.yearToPosition(0), 200);
      expect(scale.yearToPosition(1500), 450);
      expect(scale.yearToPosition(1900), 700);
      expect(scale.yearToPosition(2026), 1000);
      var previous = -1.0;
      for (var y = YearScale.minYear; y <= 2026; y++) {
        final p = scale.yearToPosition(y);
        expect(p, greaterThan(previous));
        previous = p;
      }
    });

    test('clamping and stepping', () {
      expect(scale.clampYear(-9999), -2999);
      expect(scale.clampYear(3000), 2026);
      expect(scale.stepYear(0, 1), 1);
      expect(scale.stepYear(1, -1), 0);
      expect(scale.stepYear(-2995, -10), -2999);
      expect(scale.stepYear(2020, 10), 2026);
    });

    test('upper bound follows the (fake) year', () {
      final s = YearScale(2030);
      expect(s.positionToYear(1000), 2030);
      expect(s.yearToPosition(2030), 1000);
      expect(s.breakYears.last, 2030);
      final fromClock = YearScale.forClock(() => DateTime(1975, 6, 1));
      expect(fromClock.maxYear, 1975);
      expect(fromClock.positionToYear(1000), 1975);
      expect(fromClock.stepYear(1975, 1), 1975);
    });
  });
}
