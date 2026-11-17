@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/models/game_models.dart';
import 'package:histoguessr/features/play_setup/play_setup_state.dart';

import '../features/play_setup/play_setup_test_env.dart';
import '../helpers/golden_helpers.dart';

/// Free Play setup screen (A6.1) at 1440×900: two eras, a region, one kind
/// and a time limit chosen; 128 images in the pool.
/// Regenerate ONLY this file:
/// `flutter test --update-goldens test/goldens/play_setup_golden_test.dart`.
void main() {
  setUpAll(loadGoldenFonts);

  testWidgets('play_setup: filters and summary', (tester) async {
    final env = PlayEnv(
      saved: const PlaySetup(
        eraIds: ['medieval', 'early_modern'],
        regionId: 'europe',
        kind: PlayKind.real,
        time: PlayTime.oneMinute,
      ),
    );
    env.api.countFor = (_) => const FreeGameCount(count: 128, enough: true);
    await env.open(tester);

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('play_setup.png'),
    );
  });
}
