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

  group('titleNamesAnswerYear (A12.4b)', () {
    test('a date without a comma before the year: not written twice', () {
      const title = 'Bastille Günü, 14 Temmuz 1944';
      expect(stripAnswerYear(title, 1944, 1944), title);
      expect(titleNamesAnswerYear(title, 1944, 1944), isTrue);
      expect(titleNamesAnswerYear('Paris 1900', 1900, 1900), isTrue);
    });

    test('a range counts only when it is the whole answer', () {
      expect(titleNamesAnswerYear('Paris 1870–1879', 1870, 1879), isTrue);
      expect(titleNamesAnswerYear('Paris 1875', 1870, 1879), isFalse);
    });

    test('another year, no year: still written', () {
      expect(titleNamesAnswerYear('Paris 1900', 1901, 1901), isFalse);
      expect(titleNamesAnswerYear('Galata Köprüsü', 1905, 1905), isFalse);
    });

    test('after the comma rule removed the year it is written once', () {
      final title = stripAnswerYear('Açık tramvay, 1962', 1962, 1962);
      expect(title, 'Açık tramvay');
      expect(titleNamesAnswerYear(title, 1962, 1962), isFalse);
    });
  });

  group('titleNamesAnswerYear anywhere in the title (A12.5)', () {
    test('the same year as a number of its own', () {
      for (final title in [
        "1889 Paris Dünya Fuarı'nda Eyfel Kulesi",
        "Paris Dünya Fuarı, 1889'da Eyfel Kulesi",
        'Paris’te 1889’da açılan fuar',
        'Paris (1889) fuarı',
        'Eyfel Kulesi, 31.03.1889 açılışı',
      ]) {
        expect(titleNamesAnswerYear(title, 1889, 1889), isTrue, reason: title);
      }
    });

    test('part of a longer number, another year, a range, BC: not it', () {
      for (final title in [
        '18890 kişilik fuar',
        '21889 numaralı vagon',
        '1888 Paris Fuarı',
        '1889–1900 arası Paris',
        '1870-1889 arası Paris',
        'MÖ 1889 dolaylarında Teb',
        'M.Ö. 1889 dolaylarında Teb',
        'Thebes in 1889 BC, a view',
      ]) {
        expect(titleNamesAnswerYear(title, 1889, 1889), isFalse, reason: title);
      }
    });

    test('ranges, BC and small years keep the end-only rule', () {
      expect(
        titleNamesAnswerYear('1870–1879 Galata Köprüsü', 1870, 1879),
        isFalse,
      );
      expect(titleNamesAnswerYear('1870 Galata Köprüsü', 1870, 1879), isFalse);
      expect(titleNamesAnswerYear('MÖ 438 Parthenon', -437, -437), isFalse);
      expect(titleNamesAnswerYear('Parthenon MÖ 438', -437, -437), isTrue);
      expect(titleNamesAnswerYear('14 Temmuz geçidi', 14, 14), isFalse);
    });
  });
}
