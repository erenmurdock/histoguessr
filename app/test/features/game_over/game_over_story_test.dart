import 'package:flutter/material.dart' show Text, ValueKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/models/guess_models.dart';

import '../../helpers/fake_game_api.dart';
import '../../helpers/golden_helpers.dart' show loadGoldenFonts;
import 'game_over_test_env.dart';

/// A11.2: the game-over cards open each round's story on demand.
void main() {
  setUpAll(loadGoldenFonts);

  const story = RoundStory(
    tr: 'Köprü 1875 yılında açıldı. <i>İkinci</i> satır.',
    en: 'The bridge opened in 1875.',
    sourceUrl: 'https://example.org/bridge',
  );

  late GameOverEnv env;

  void withStories() {
    env.gameIsOver();
    env.api.summary = makeFinishedGame(
      total: 27000,
      rounds: [
        makeFinishedRound(number: 1, titleTr: 'Birinci', story: story),
        makeFinishedRound(number: 2, titleTr: 'İkinci'),
        makeFinishedRound(
          number: 3,
          titleTr: 'Üçüncü',
          story: const RoundStory(tr: 'Yalnız Türkçe hikâye.'),
        ),
        makeFinishedRound(number: 4, titleTr: 'Dördüncü'),
        makeFinishedRound(number: 5, titleTr: 'Beşinci'),
      ],
    );
  }

  setUp(() => env = GameOverEnv());

  testWidgets('a link only for rounds with a story; opens the dialog', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    withStories();
    await env.open(tester);

    expect(find.text('Hikâyesi'), findsNWidgets(2));
    final link = find.bySemanticsLabel('Birinci: hikâyesi');
    expect(tester.getSize(link).height, greaterThanOrEqualTo(44));
    await tester.tap(link);
    await tester.pumpAndSettle();
    final text = tester.widget<Text>(
      find.byKey(const ValueKey('story-dialog-text')),
    );
    // the whole story, as plain text (markup is not interpreted)
    expect(text.data, story.tr);
    expect(text.maxLines, isNull);

    await tester.tap(find.byKey(const ValueKey('story-dialog-source')));
    await tester.pump();
    expect(env.share.opened, [Uri.parse('https://example.org/bridge')]);

    await tester.tap(find.byKey(const ValueKey('story-dialog-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('story-dialog')), findsNothing);
    handle.dispose();
  });

  testWidgets('a story without a source: no source link', (tester) async {
    withStories();
    await env.open(tester);
    await tester.tap(find.text('Hikâyesi').last);
    await tester.pumpAndSettle();
    expect(find.text('Yalnız Türkçe hikâye.'), findsOneWidget);
    expect(find.byKey(const ValueKey('story-dialog-source')), findsNothing);
  });

  testWidgets('spoiler rule: the share text carries no story and no answer', (
    tester,
  ) async {
    withStories();
    await env.open(tester);
    await tester.tap(find.text('Kopyala'));
    await tester.pump();
    final shared = env.share.copied.single;
    for (final secret in [
      'Köprü',
      '1875',
      'bridge',
      'Birinci',
      'Galata',
      'İstanbul',
      'example.org',
    ]) {
      expect(shared.contains(secret), isFalse, reason: secret);
    }
  });
}
