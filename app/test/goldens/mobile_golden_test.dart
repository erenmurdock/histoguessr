@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_motion.dart';
import 'package:histoguessr/core/api/models/round_models.dart';
import 'package:histoguessr/core/widgets/input_modality.dart';
import 'package:histoguessr/features/guess/guess_screen.dart';

import '../features/guess/guess_test_app.dart';
import '../helpers/fake_game_api.dart';
import '../helpers/golden_helpers.dart';

/// Mobile guess / result screens and the hints sheet (A9.1a), 390x844 like
/// designs 9 and 10, fake photo and fake map (the real map never enters a
/// golden). Regenerate ONLY this file:
/// `flutter test --update-goldens test/goldens/mobile_golden_test.dart`.
void main() {
  const size = Size(390, 844);

  setUpAll(loadGoldenFonts);

  late GuessTestEnv env;

  Future<void> open(WidgetTester tester, {List<HintCard>? hints}) async {
    InputModality.reset();
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    env = GuessTestEnv();
    env.api.startRounds.add(
      makeStart(
        makeRound(
          number: 2,
          deadline: t0.add(const Duration(seconds: 84)),
          hints: hints ?? const [],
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
  }

  Future<void> dropPin(WidgetTester tester) async {
    await tester.tap(find.text('Nerede?'));
    await tester.pump(const Duration(milliseconds: 10));
    await tester.tap(find.byKey(const ValueKey('fake-map')));
    await tester.pump(const Duration(milliseconds: 10));
  }

  testWidgets('mobile_guess_year: "When?" tab', (tester) async {
    await open(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('mobile_guess_year.png'),
    );
  });

  testWidgets('mobile_guess_map: "Where?" tab with a pin', (tester) async {
    await open(tester);
    await dropPin(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('mobile_guess_map.png'),
    );
  });

  testWidgets('mobile_result: score, breakdown, map', (tester) async {
    await open(tester, hints: [hintCard(1)]);
    await dropPin(tester);
    env.api.guessResults.add(
      makeResult(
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
      ),
    );
    await tester.tap(find.text('Tahmin et'));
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
      matchesGoldenFile('mobile_result.png'),
    );
  });

  testWidgets('mobile_hints_sheet: two hints open', (tester) async {
    await open(tester, hints: [hintCard(1), hintCard(2)]);
    await tester.tap(find.bySemanticsLabel(RegExp('^İpuçları')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('mobile_hints_sheet.png'),
    );
  });
}
