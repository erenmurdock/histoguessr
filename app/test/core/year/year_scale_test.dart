import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/year/year_scale.dart';

const String _nb = '\u00A0';

String _fmt(int y) => formatYear(y, bcLabel: 'MÖ', adLabel: 'MS');
String _range(int a, int b) =>
    formatYearRange(a, b, bcLabel: 'MÖ', adLabel: 'MS');

void main() {
  group('formatYear (A12.3)', () {
    test('1000 and later without an era, earlier with one', () {
      expect(_fmt(1907), '1907');
      expect(_fmt(1000), '1000');
      expect(_fmt(2026), '2026');
      expect(_fmt(999), 'MS${_nb}999');
      expect(_fmt(1), 'MS${_nb}1');
      expect(_fmt(79), 'MS${_nb}79');
      expect(_fmt(0), 'MÖ${_nb}1');
      expect(_fmt(-1), 'MÖ${_nb}2');
      expect(_fmt(-437), 'MÖ${_nb}438');
      expect(_fmt(-2999), 'MÖ${_nb}3000');
    });

    test('never produces year 0, never an ordinary space', () {
      for (var y = -3000; y <= 2100; y++) {
        expect(displayYear(y).number, greaterThanOrEqualTo(1));
        expect(_fmt(y), isNot(contains('${_nb}0')));
        expect(_fmt(y), isNot(contains(' ')));
        expect(_fmt(y), isNot(contains('\u2060')));
      }
    });

    test('English labels', () {
      expect(formatYear(0, bcLabel: 'BC', adLabel: 'AD'), 'BC${_nb}1');
      expect(formatYear(1909, bcLabel: 'BC', adLabel: 'AD'), '1909');
      expect(formatYear(79, bcLabel: 'BC', adLabel: 'AD'), 'AD${_nb}79');
    });
  });

  group('formatYearRange (A12.3)', () {
    test('one year', () {
      expect(_range(1907, 1907), '1907');
      expect(_range(-437, -437), 'MÖ${_nb}438');
    });

    test('same era: one label', () {
      expect(_range(1870, 1879), '1870–1879');
      expect(_range(79, 90), 'MS${_nb}79–90');
      expect(_range(900, 1100), 'MS${_nb}900–1100');
      expect(_range(-437, -432), 'MÖ${_nb}438–433');
    });

    test('era changes: both labels, no-break spaces', () {
      expect(_range(-19, 15), 'MÖ${_nb}20$_nb–${_nb}MS${_nb}15');
      expect(_range(-19, 1200), 'MÖ${_nb}20$_nb–${_nb}1200');
      for (final r in [_range(-19, 15), _range(79, 90), _range(1870, 1879)]) {
        expect(r, isNot(contains(' ')));
        expect(r, isNot(contains('\u2060')));
      }
    });
  });

  group('formatYearWithEra (year picker)', () {
    test('always with the era label', () {
      String f(int y) => formatYearWithEra(y, bcLabel: 'MÖ', adLabel: 'MS');
      expect(f(1909), 'MS 1909');
      expect(f(0), 'MÖ 1');
      expect(f(-2999), 'MÖ 3000');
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
