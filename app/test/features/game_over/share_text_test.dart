import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/config/app_config.dart';
import 'package:histoguessr/features/game_over/round_picks.dart';
import 'package:histoguessr/features/game_over/share_text.dart';

void main() {
  group('squareEmoji thresholds', () {
    test('>= 4000 orange, >= 2500 yellow, >= 1000 brown, else black', () {
      expect(squareEmoji(5000), '🟧');
      expect(squareEmoji(4000), '🟧');
      expect(squareEmoji(3999), '🟨');
      expect(squareEmoji(2500), '🟨');
      expect(squareEmoji(2499), '🟫');
      expect(squareEmoji(1000), '🟫');
      expect(squareEmoji(999), '⬛');
      expect(squareEmoji(0), '⬛');
    });
  });

  group('buildShareText', () {
    String build({required String heading}) => buildShareText(
      heading: heading,
      totalText: '33.841',
      maxText: '50.000',
      yearLabel: 'Yıl',
      locationLabel: 'Konum',
      yearScores: [4200, 4000, 1500, 0, 5000],
      locationScores: [4100, 4900, 4000, 1200, 3000],
      siteName: 'histoguessr.com',
    );

    test('free play', () {
      expect(
        build(heading: 'HistoGuessr · Serbest oyun'),
        'HistoGuessr · Serbest oyun\n'
        '33.841 / 50.000\n'
        'Yıl 🟧🟧🟫⬛🟧\n'
        'Konum 🟧🟧🟧🟫🟨\n'
        'histoguessr.com',
      );
    });

    test('daily: the date is in the heading', () {
      final text = build(heading: 'HistoGuessr · Günlük · 17 Kasım');
      expect(text.split('\n').first, 'HistoGuessr · Günlük · 17 Kasım');
      expect(text.split('\n'), hasLength(5));
    });

    test('has no answer: no raw scores', () {
      final text = build(heading: 'HistoGuessr · Serbest oyun');
      expect(text, isNot(contains('4200')));
      expect(text, isNot(contains('1500')));
    });
  });

  group('pickBestAndHardest', () {
    test('empty list', () => expect(pickBestAndHardest([]), isNull));

    test('highest and lowest', () {
      final p = pickBestAndHardest([5000, 9000, 300, 4000, 7000])!;
      expect(p.bestIndex, 1);
      expect(p.hardestIndex, 2);
    });

    test('ties: the first round wins', () {
      final p = pickBestAndHardest([9000, 100, 9000, 100, 5000])!;
      expect(p.bestIndex, 0);
      expect(p.hardestIndex, 1);
    });

    test('all equal: only the best part', () {
      final p = pickBestAndHardest([4000, 4000, 4000, 4000, 4000])!;
      expect(p.bestIndex, 0);
      expect(p.hardestIndex, isNull);
    });

    test('one round', () {
      final p = pickBestAndHardest([1234])!;
      expect(p.bestIndex, 0);
      expect(p.hardestIndex, isNull);
    });
  });

  group('AppConfig.siteNameFrom', () {
    test('host of the URL', () {
      expect(
        AppConfig.siteNameFrom('https://histoguessr.com/'),
        'histoguessr.com',
      );
      expect(
        AppConfig.siteNameFrom('http://www.example.org/a/b?x=1'),
        'www.example.org',
      );
      expect(AppConfig.siteNameFrom('histoguessr.com'), 'histoguessr.com');
    });

    test('blank or unusable: the plain brand name', () {
      expect(AppConfig.siteNameFrom(''), 'histoguessr');
      expect(AppConfig.siteNameFrom('   '), 'histoguessr');
      expect(AppConfig.siteNameFrom('https://'), 'histoguessr');
    });
  });
}
