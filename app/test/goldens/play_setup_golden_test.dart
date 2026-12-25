@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/models/game_models.dart';
import 'package:histoguessr/features/play_setup/play_setup_state.dart';

import '../features/play_setup/play_setup_test_env.dart';
import '../helpers/golden_helpers.dart';

/// Free Play setup screen (A12.4b, design 01): two eras, a region, one kind
/// and a time limit chosen; 128 photos match. Desktop 1440×900, phone
/// 390×844.
/// Regenerate ONLY this file:
/// `flutter test --update-goldens test/goldens/play_setup_golden_test.dart`.
void main() {
  setUpAll(loadGoldenFonts);

  for (final (name, size) in const [
    ('play_setup', Size(1440, 900)),
    ('play_setup_phone', Size(390, 844)),
  ]) {
    testWidgets('$name: choices and count', (tester) async {
      final env = PlayEnv(
        saved: const PlaySetup(
          eraIds: ['medieval', 'early_modern'],
          regionId: 'europe',
          kind: PlayKind.real,
          time: PlayTime.oneMinute,
        ),
      );
      env.api.countFor = (_) => const FreeGameCount(count: 128, enough: true);
      await env.open(tester, size: size);
      await precacheImages(tester);
      // The leaves of the count have turned.
      await tester.pump(const Duration(milliseconds: 400));

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('$name.png'),
      );
    });
  }
}
