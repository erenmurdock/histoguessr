/// Pure helpers of the Daily screen (A6.2). No Flutter imports.
library;

/// "05:07:09": hours, minutes, seconds of [remaining], two digits each. Negative
/// durations show "00:00:00"; whole hours may exceed 99 only in theory (the
/// next daily is always less than 25 hours away).
String formatCountdown(Duration remaining) {
  final total = remaining.isNegative ? 0 : remaining.inSeconds;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(total ~/ 3600)}:${two(total % 3600 ~/ 60)}:${two(total % 60)}';
}

/// Whole seconds left until [next] when the server clock reads [serverNow],
/// rounded UP (so the display never shows 00:00:00 before the day rolls over).
int secondsUntil(DateTime next, DateTime serverNow) {
  final ms = next.difference(serverNow).inMilliseconds;
  return ms <= 0 ? 0 : (ms + 999) ~/ 1000;
}
