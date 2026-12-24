@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_motion.dart';
import 'package:histoguessr/core/api/models/guess_models.dart';
import 'package:histoguessr/core/api/models/resume_models.dart';
import 'package:histoguessr/core/widgets/input_modality.dart';
import 'package:histoguessr/features/guess/guess_screen.dart';

import '../features/guess/guess_test_app.dart';
import '../helpers/fake_game_api.dart';
import '../helpers/golden_helpers.dart';

/// Round result with the story (A11.1 / A11.2): every hint card of the closed
/// round and the story, opened through `resume_game` (a page reload), fake
/// photo and fake map. Regenerate ONLY this file:
/// `flutter test --update-goldens test/goldens/guess_round_result_story_golden_test.dart`.
void main() {
  setUpAll(loadGoldenFonts);

  const story = RoundStory(
    tr:
        'Galata Köprüsü 1875 yılında Haliç üzerinde açıldı. Köprünün iki katı '
        'vardı; alt katında dükkânlar ve kahvehaneler sıralanıyordu. Vapurlar '
        'köprünün altından geçebilsin diye orta bölümü açılabiliyordu. '
        'Yüzyılın sonunda köprü kentin en kalabalık yeri olmuştu.',
    en: 'The Galata Bridge opened over the Golden Horn in 1875.',
    sourceUrl: 'https://example.org/galata',
  );

  Future<void> open(WidgetTester tester, Size size) async {
    InputModality.reset();
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final env = GuessTestEnv();
    final result = makeResult(
      number: 2,
      yearScore: 2954,
      locationScore: 4015,
      guessYear: 1902,
      yearMin: 1905,
      yearMax: 1905,
      distanceKm: 329,
      hintPenalty: 500,
      author: 'Ara Güler',
      license: 'CC BY-SA 4.0',
      game: makeGame(total: 12600, played: 2),
      allHints: [hintCard(1), hintCard(2), hintCard(3)],
      story: story,
    );
    env.api.resumes.add(
      ResumeResult(
        game: result.game,
        round: makeRound(number: 2, hints: [hintCard(1)]),
        result: result,
      ),
    );
    await tester.pumpWidget(env.app());
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    await tester.runAsync(() async {
      await precacheImage(
        MemoryImage(fakePhotoBytes),
        tester.element(find.byType(GuessScreen)),
      );
    });
    await tester.pump();
    // A12.3: let the photo finish developing.
    await tester.pump(AppMotion.develop);
    // A12.3: the result sequence and the score badge, frame by frame (one
    // long pump would be a single frame).
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets('guess_round_result_story: card under the hints (1440x900)', (
    tester,
  ) async {
    await open(tester, const Size(1440, 900));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('guess_round_result_story.png'),
    );
  });

  testWidgets('guess_round_result_story_caption: low window (1366x650)', (
    tester,
  ) async {
    await open(tester, const Size(1366, 650));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('guess_round_result_story_caption.png'),
    );
  });

  testWidgets('mobile_result_story: 390x844', (tester) async {
    await open(tester, const Size(390, 844));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('mobile_result_story.png'),
    );
  });
}
