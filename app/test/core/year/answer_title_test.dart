import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/year/answer_title.dart';

void main() {
  group('stripAnswerYear (A12.3)', () {
    test('the answer year at the end goes with its comma', () {
      expect(
        stripAnswerYear("Rio de Janeiro'da açık tramvay, 1962", 1962, 1962),
        "Rio de Janeiro'da açık tramvay",
      );
      expect(stripAnswerYear('Open tram, 1962.', 1962, 1962), 'Open tram');
    });

    test('a range at the end, with either dash', () {
      expect(stripAnswerYear('Galata, 1870–1879', 1870, 1879), 'Galata');
      expect(stripAnswerYear('Galata, 1870-1879', 1870, 1879), 'Galata');
      expect(stripAnswerYear('Galata, 1870 – 1879', 1870, 1879), 'Galata');
      // A year inside the answer range counts as the answer's year.
      expect(stripAnswerYear('Galata, 1875', 1870, 1879), 'Galata');
    });

    test('a year in brackets at the end', () {
      expect(
        stripAnswerYear('Galata Köprüsü (1905)', 1905, 1905),
        'Galata Köprüsü',
      );
    });

    test('eras: BC and AD words before or after the number', () {
      expect(stripAnswerYear('Parthenon, MÖ 438', -437, -437), 'Parthenon');
      expect(stripAnswerYear('Parthenon, 438 BC', -437, -437), 'Parthenon');
      expect(
        stripAnswerYear('Parthenon, M.Ö. 438–433', -437, -432),
        'Parthenon',
      );
      expect(stripAnswerYear('Pompeii, MS 79', 79, 79), 'Pompeii');
      expect(stripAnswerYear('Pompeii, AD 79', 79, 79), 'Pompeii');
      expect(stripAnswerYear('Augustus, MÖ 20 – MS 15', -19, 15), 'Augustus');
    });

    test('a year that is not the answer stays', () {
      expect(stripAnswerYear('Tram, 1962', 1970, 1970), 'Tram, 1962');
      expect(
        stripAnswerYear('Galata, 1860–1879', 1870, 1879),
        'Galata, 1860–1879',
      );
      // 438 BC is not AD 438.
      expect(stripAnswerYear('Parthenon, 438', -437, -437), 'Parthenon, 438');
    });

    test('a year in the middle of the title stays', () {
      expect(
        stripAnswerYear('1962 Dünya Kupası finali, Santiago', 1962, 1962),
        '1962 Dünya Kupası finali, Santiago',
      );
      expect(
        stripAnswerYear('Expo 1900 pavyonu, Paris', 1900, 1900),
        'Expo 1900 pavyonu, Paris',
      );
    });

    test('no comma, no brackets: the year is part of the name', () {
      expect(stripAnswerYear('Apollo 11', 11, 11), 'Apollo 11');
      expect(stripAnswerYear('Paris 1900', 1900, 1900), 'Paris 1900');
    });

    test('never empties the title; plain titles unchanged', () {
      expect(stripAnswerYear(', 1962', 1962, 1962), ', 1962');
      expect(stripAnswerYear('Galata Köprüsü', 1905, 1905), 'Galata Köprüsü');
      expect(stripAnswerYear('', 1905, 1905), '');
    });
  });
}
