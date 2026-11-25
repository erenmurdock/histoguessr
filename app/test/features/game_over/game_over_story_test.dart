import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/models/guess_models.dart';
import 'package:histoguessr/core/widgets/story_card.dart';

import '../../helpers/fake_game_api.dart';
import '../../helpers/golden_helpers.dart' show loadGoldenFonts;
import '../../helpers/tap_target_audit.dart';
import 'game_over_test_env.dart';

/// A11.2: the Game Over table opens each round's story on demand.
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

  testWidgets('a toggle only for rounds with a story; opens and closes', (
    tester,
  ) async {
    withStories();
    await env.open(tester);

    expect(find.byKey(const ValueKey('story-toggle-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('story-toggle-1')), findsNothing);
    expect(find.byKey(const ValueKey('story-toggle-2')), findsOneWidget);
    expect(find.byType(StoryCard), findsNothing, reason: 'closed at first');

    await tester.tap(find.byKey(const ValueKey('story-toggle-0')));
    await tester.pump();
    expect(find.byKey(const ValueKey('rounds-story-0')), findsOneWidget);
    final text = tester.widget<Text>(find.byKey(const ValueKey('story-text')));
    // the whole story, as plain text (markup is not interpreted)
    expect(text.data, story.tr);
    expect(text.maxLines, isNull);
    expect(find.byKey(const ValueKey('story-read-more')), findsNothing);
    expect(find.text('Hikâyeyi gizle'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('story-source')));
    await tester.pump();
    expect(env.share.opened, [Uri.parse('https://example.org/bridge')]);

    await tester.tap(find.byKey(const ValueKey('story-toggle-0')));
    await tester.pump();
    expect(find.byKey(const ValueKey('rounds-story-0')), findsNothing);
    expect(find.text('Hikâyeyi göster'), findsNWidgets(2));
  });

  testWidgets('the toggle reports its expanded state and is 44 px', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    withStories();
    await env.open(tester);
    final toggle = find.byKey(const ValueKey('story-toggle-0'));
    expect(tester.getSize(toggle).height, greaterThanOrEqualTo(44));
    expect(tester.getSemantics(toggle), isSemantics(isExpanded: false));
    await tester.tap(toggle);
    await tester.pump();
    expect(tester.getSemantics(toggle), isSemantics(isExpanded: true));
    expect(smallTapTargets(tester), isEmpty);
    handle.dispose();
  });

  testWidgets('a story without a source: no source link', (tester) async {
    withStories();
    await env.open(tester);
    await tester.tap(find.byKey(const ValueKey('story-toggle-2')));
    await tester.pump();
    expect(find.text('Yalnız Türkçe hikâye.'), findsOneWidget);
    expect(find.byKey(const ValueKey('story-source')), findsNothing);
  });

  testWidgets('narrow screens: no overflow with an open story', (tester) async {
    for (final size in const [Size(360, 740), Size(390, 844), Size(800, 900)]) {
      env = GameOverEnv();
      withStories();
      await tester.pumpWidget(const SizedBox());
      await env.open(tester, size: size);
      await tester.ensureVisible(find.byKey(const ValueKey('story-toggle-0')));
      await tester.tap(find.byKey(const ValueKey('story-toggle-0')));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: '$size');
    }
  });

  testWidgets('spoiler rule: the share text carries no story and no answer', (
    tester,
  ) async {
    withStories();
    await env.open(tester);
    await tester.tap(find.text('Metni kopyala'));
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
