@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_motion.dart';
import 'package:histoguessr/core/widgets/input_modality.dart';
import 'package:histoguessr/features/guess/guess_screen.dart';

import '../features/guess/guess_test_app.dart';
import '../helpers/fake_game_api.dart';
import '../helpers/golden_helpers.dart';

/// Desktop guess screen with a fake photo and fake map. Regenerate ONLY this
/// file: `flutter test --update-goldens test/goldens/guess_screen_golden_test.dart`.
void main() {
  const size = Size(1440, 900);

  setUpAll(loadGoldenFonts);

  Future<void> open(WidgetTester tester, GuessTestEnv env) async {
    InputModality.reset();
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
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
  }

  testWidgets('guess_screen_desktop: timed round, one hint, pin dropped', (
    tester,
  ) async {
    final env = GuessTestEnv();
    env.api.startRounds.add(
      makeStart(
        makeRound(
          number: 2,
          deadline: t0.add(const Duration(seconds: 84)),
          hints: [hintCard(1)],
        ),
        game: makeGame(total: 6404, played: 1),
      ),
    );
    await open(tester, env);
    await tester.tap(find.byKey(const ValueKey('fake-map')));
    await tester.pump(const Duration(milliseconds: 10));

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('guess_screen_desktop.png'),
    );
  });

  testWidgets('guess_screen_result: round result (animation finished)', (
    tester,
  ) async {
    final env = GuessTestEnv();
    env.api.startRounds.add(makeStart(makeRound(), game: makeGame(total: 0)));
    await open(tester, env);
    await tester.tap(find.byKey(const ValueKey('fake-map')));
    await tester.pump(const Duration(milliseconds: 10));
    env.api.guessResults.add(makeResult());
    await tester.tap(buttonLabeled('Tahmin et'));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    // A5.4: the finished state of the result animation.
    // A12.3: the result sequence and the score badge, frame by frame (one
    // long pump would be a single frame).
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pump(const Duration(milliseconds: 50));

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('guess_screen_result.png'),
    );
  });
}
