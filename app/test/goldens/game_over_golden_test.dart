@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/widgets/input_modality.dart';
import 'package:histoguessr/features/game_over/game_over_view.dart';

import '../features/game_over/game_over_test_env.dart';
import '../features/guess/guess_test_app.dart';
import '../helpers/fake_game_api.dart';
import '../helpers/golden_helpers.dart';

/// Game Over screen (A5.5): 5 rounds (real and AI, a range, a BC year, a round
/// with a hint penalty, one without a guess), fake thumbnails.
/// Regenerate ONLY this file:
/// `flutter test --update-goldens test/goldens/game_over_golden_test.dart`.
void main() {
  setUpAll(loadGoldenFonts);

  for (final e in const {
    'game_over': Size(1536, 730),
    'game_over_phone': Size(390, 2500),
  }.entries) {
    testWidgets('${e.key}: total, squares, photo cards', (tester) async {
      final size = e.value;
      InputModality.reset();
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final env = GameOverEnv();
      env.api.summary = makeFinishedGame(
        total: 33841,
        rounds: [
          makeFinishedRound(
            number: 1,
            titleTr: 'Galata Köprüsü',
            yearMin: 1905,
            yearMax: 1905,
            guessYear: 1900,
            yearScore: 4200,
            locationScore: 4100,
            distanceKm: 4,
          ),
          makeFinishedRound(
            number: 2,
            titleTr: 'Parthenon',
            yearMin: -437,
            yearMax: -432,
            guessYear: -440,
            yearError: 3,
            yearScore: 4800,
            locationScore: 4950,
            distanceKm: 12,
            kind: 'ai',
          ),
          makeFinishedRound(
            number: 3,
            titleTr: 'Ankara Garı',
            yearMin: 1937,
            yearMax: 1939,
            guessYear: 1920,
            yearError: 17,
            yearScore: 1500,
            locationScore: 2600,
            hintPenalty: 500,
            distanceKm: 303,
          ),
          makeFinishedRound(
            number: 4,
            titleTr: 'Dolmabahçe Sarayı',
            yearMin: 1856,
            yearMax: 1856,
            guessYear: null,
          ),
          makeFinishedRound(
            number: 5,
            titleTr: 'Efes Antik Kenti',
            yearMin: 1890,
            yearMax: 1895,
            guessYear: 1893,
            yearError: 0,
            yearScore: 5000,
            locationScore: 3900,
            distanceKm: 8,
            kind: 'ai',
          ),
        ],
      );
      env.gameIsOver(total: 33841);
      await tester.pumpWidget(env.app());
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      await tester.runAsync(() async {
        await precacheImage(
          MemoryImage(fakePhotoBytes),
          tester.element(find.byType(GameOverView)),
        );
      });
      await tester.pump();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('${e.key}.png'),
      );
    });
  }
}
