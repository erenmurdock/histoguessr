import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/models/guess_models.dart';
import 'package:histoguessr/features/game_over/game_over_view.dart';

import '../../helpers/fake_game_api.dart';
import '../../helpers/golden_helpers.dart' show loadGoldenFonts;
import 'game_over_test_env.dart';

/// A12.4d: the place of the answer on the game-over cards, under the title.
void main() {
  setUpAll(loadGoldenFonts);

  Future<void> open(WidgetTester tester, GameOverEnv env, Size size) async {
    env.gameIsOver();
    env.api.summary = makeFinishedGame(
      total: 27000,
      rounds: [
        for (var n = 1; n <= 5; n++)
          makeFinishedRound(
            number: n,
            titleTr: n == 3
                ? 'Eminönü rıhtımında bekleyen kayıklar'
                : 'Kare $n',
            titleEn: 'Photo $n',
            locationTr: switch (n) {
              1 => 'Cezayir',
              2 => 'Çok uzun bir yer adı, ' * 6,
              4 => null,
              _ => 'İstanbul, Türkiye',
            },
            locationEn: 'Algiers',
            hintPenalty: n == 5 ? 500 : 0,
            story: const RoundStory(tr: 'Hikâye.'),
          ),
      ],
    );
    await env.open(tester, size: size);
  }

  for (final size in const [
    Size(360, 740),
    Size(390, 664),
    Size(390, 844),
    Size(1536, 730),
    Size(1920, 910),
  ]) {
    testWidgets('own line under the title, read aloud, no overflow, '
        '${size.width.round()}x${size.height.round()}', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, GameOverEnv(), size);
      final lines = find.byKey(const ValueKey('round-location'));
      expect(lines, findsNWidgets(4)); // round 4 has no label
      expect(tester.widget<Text>(lines.first).data, 'Cezayir');
      // One line each, also the very long one.
      final heights = {
        for (final e in lines.evaluate()) e.size!.height.round(),
      };
      expect(heights, hasLength(1));
      expect(
        tester.getTopLeft(lines.first).dy,
        greaterThan(tester.getTopLeft(find.textContaining('Kare 1').last).dy),
      );
      expect(
        find.bySemanticsLabel(RegExp('^Tur 1: Kare 1, Cezayir, ')),
        findsOneWidget,
      );
      if (size.width >= 900) {
        final scroll = tester.state<ScrollableState>(
          find
              .descendant(
                of: find.byType(GameOverView),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(scroll.position.maxScrollExtent, 0);
      }
      expect(tester.takeException(), isNull);
      handle.dispose();
    });
  }

  testWidgets('English label', (tester) async {
    await open(
      tester,
      GameOverEnv(locale: const Locale('en')),
      const Size(1536, 730),
    );
    expect(find.text('Algiers'), findsNWidgets(5));
  });
}
