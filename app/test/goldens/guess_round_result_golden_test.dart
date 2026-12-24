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

/// Round result screen (A5.4), animation finished, fake photo and fake map
/// (the real map never enters a golden). Regenerate ONLY this file:
/// `flutter test --update-goldens test/goldens/guess_round_result_golden_test.dart`.
void main() {
  const size = Size(1440, 900);

  setUpAll(loadGoldenFonts);

  testWidgets('guess_round_result: 2 hints, source line, year range', (
    tester,
  ) async {
    InputModality.reset();
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final env = GuessTestEnv();
    env.api.startRounds.add(
      makeStart(
        makeRound(number: 2, hints: [hintCard(1), hintCard(2)]),
        game: makeGame(total: 6631, played: 1),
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

    await tester.tap(find.byKey(const ValueKey('fake-map')));
    await tester.pump(const Duration(milliseconds: 10));
    env.api.guessResults.add(
      makeResult(
        number: 2,
        yearScore: 2954,
        locationScore: 4015,
        guessYear: 1902,
        yearMin: 1905,
        yearMax: 1905,
        distanceKm: 329,
        hintPenalty: 1000,
        author: 'Ara Güler',
        license: 'CC BY-SA 4.0',
        game: makeGame(total: 12600, played: 2),
      ),
    );
    await tester.tap(buttonLabeled('Tahmin et'));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    // A12.3: the result sequence and the score badge, frame by frame (one
    // long pump would be a single frame).
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pump(const Duration(milliseconds: 50));

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('guess_round_result.png'),
    );
  });
}
