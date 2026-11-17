import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/features/daily/daily_format.dart';

void main() {
  group('formatCountdown', () {
    test('hours, minutes, seconds with two digits', () {
      expect(
        formatCountdown(const Duration(hours: 5, minutes: 7, seconds: 9)),
        '05:07:09',
      );
      expect(formatCountdown(const Duration(seconds: 59)), '00:00:59');
      expect(
        formatCountdown(const Duration(hours: 23, minutes: 59, seconds: 59)),
        '23:59:59',
      );
    });

    test('zero and negative show 00:00:00', () {
      expect(formatCountdown(Duration.zero), '00:00:00');
      expect(formatCountdown(const Duration(seconds: -5)), '00:00:00');
    });
  });

  group('secondsUntil', () {
    final next = DateTime.utc(2026, 11, 18, 21);

    test('rounds up so 00:00:00 only shows at the rollover', () {
      expect(
        secondsUntil(next, next.subtract(const Duration(milliseconds: 1))),
        1,
      );
      expect(
        secondsUntil(next, next.subtract(const Duration(milliseconds: 1500))),
        2,
      );
      expect(secondsUntil(next, next.subtract(const Duration(hours: 1))), 3600);
    });

    test('at or after the start: 0', () {
      expect(secondsUntil(next, next), 0);
      expect(secondsUntil(next, next.add(const Duration(minutes: 2))), 0);
    });
  });
}
