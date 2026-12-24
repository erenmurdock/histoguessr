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

/// Narrow desktop windows (A9.1b): 900-1100 px wide must keep the desktop
/// layout. Taken BEFORE the dead narrow-layout code was removed, they pin the
/// look so the clean-up cannot change it. Regenerate ONLY this file:
/// `flutter test --update-goldens test/goldens/desktop_narrow_golden_test.dart`.
void main() {
  setUpAll(loadGoldenFonts);

  Future<GuessTestEnv> open(WidgetTester tester, Size size) async {
    InputModality.reset();
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final env = GuessTestEnv();
    env.api.startRounds.add(
      makeStart(
        makeRound(
          number: 2,
          deadline: t0.add(const Duration(seconds: 84)),
          hints: [hintCard(1), hintCard(2)],
        ),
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
    return env;
  }

  for (final size in const [Size(960, 700), Size(1024, 768)]) {
    final tag = '${size.width.toInt()}x${size.height.toInt()}';

    testWidgets('desktop_narrow_guess_$tag', (tester) async {
      await open(tester, size);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('desktop_narrow_guess_$tag.png'),
      );
    });

    testWidgets('desktop_narrow_result_$tag', (tester) async {
      final env = await open(tester, size);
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
        matchesGoldenFile('desktop_narrow_result_$tag.png'),
      );
    });
  }
}
