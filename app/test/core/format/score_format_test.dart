import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/format/score_format.dart';

void main() {
  test('thousands separator follows the language', () {
    expect(formatScore(6404, 'tr'), '6.404');
    expect(formatScore(6404, 'en'), '6,404');
    expect(formatScore(0, 'tr'), '0');
    expect(formatScore(999, 'tr'), '999');
    expect(formatScore(31000, 'en'), '31,000');
  });
}
