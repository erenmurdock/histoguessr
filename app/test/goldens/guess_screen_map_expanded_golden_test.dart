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

/// Guess screen with the enlarged map (A12.2: the enlarge button opens it
/// over 65 % of the photo area, pin dropped).
/// Regenerate ONLY this file: `flutter test --update-goldens
/// test/goldens/guess_screen_map_expanded_golden_test.dart`.
void main() {
  setUpAll(loadGoldenFonts);

  testWidgets('guess_screen_map_expanded: enlarged map over the photo', (
    tester,
  ) async {
    final env = GuessTestEnv();
    InputModality.reset();
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    env.api.startRounds.add(
      makeStart(
        makeRound(deadline: t0.add(const Duration(seconds: 84))),
        game: makeGame(total: 6404, played: 1),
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
    await tester.tap(find.byKey(const ValueKey('map-enlarge')));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // Keyboard-free run: no focus ring in the picture.
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('guess_screen_map_expanded.png'),
    );
  });
}
