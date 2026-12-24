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

/// First-game tour (A11.0b): desktop 1440x900 and mobile 390x844, steps 1
/// (photo) and 3 (year). Fake photo and fake map. Regenerate ONLY this file:
/// `flutter test --update-goldens test/goldens/onboarding_tour_golden_test.dart`.
void main() {
  setUpAll(loadGoldenFonts);

  Future<void> open(WidgetTester tester, Size size, {required int step}) async {
    InputModality.reset();
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final env = GuessTestEnv(onboarding: FakeOnboardingStorage(seen: false));
    env.api.startRounds.add(
      makeStart(makeRound(number: 2), game: makeGame(total: 6631, played: 1)),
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
    for (var s = 0; s < step; s++) {
      await tester.tap(find.byKey(const ValueKey('tour-next')));
      await tester.pump(const Duration(milliseconds: 400));
    }
    // Let the spotlight settle on its target.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
  }

  const desktop = Size(1440, 900);
  const mobile = Size(390, 844);

  testWidgets('onboarding_tour_desktop_step1: photo', (tester) async {
    await open(tester, desktop, step: 0);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('onboarding_tour_desktop_step1.png'),
    );
  });

  testWidgets('onboarding_tour_desktop_step3: year', (tester) async {
    await open(tester, desktop, step: 2);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('onboarding_tour_desktop_step3.png'),
    );
  });

  testWidgets('onboarding_tour_mobile_step1: photo', (tester) async {
    await open(tester, mobile, step: 0);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('onboarding_tour_mobile_step1.png'),
    );
  });

  testWidgets('onboarding_tour_mobile_step3: year', (tester) async {
    await open(tester, mobile, step: 2);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('onboarding_tour_mobile_step3.png'),
    );
  });
}
