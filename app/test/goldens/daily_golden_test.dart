@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/app/app_router.dart';
import 'package:histoguessr/core/api/models/game_models.dart';

import '../features/play_setup/play_setup_test_env.dart';
import '../helpers/fake_game_api.dart';
import '../helpers/golden_helpers.dart';

/// Daily Challenge page (A6.2) at 1440×900: not started, and completed with
/// the countdown strip. Regenerate ONLY this file:
/// `flutter test --update-goldens test/goldens/daily_golden_test.dart`.
void main() {
  setUpAll(loadGoldenFonts);

  Future<void> shoot(
    WidgetTester tester,
    DailyStatus status,
    String file, {
    Size size = const Size(1440, 900),
  }) async {
    final env = PlayEnv(initialLocation: AppRoutes.daily);
    env.api.dailyStatuses.add(status);
    await env.open(tester, size: size);
    // The leaves have turned.
    await tester.pump(const Duration(milliseconds: 400));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile(file));
  }

  testWidgets('daily_not_started', (tester) async {
    await shoot(tester, makeDailyStatus(), 'daily_not_started.png');
  });

  testWidgets('daily_in_progress_phone', (tester) async {
    await shoot(
      tester,
      makeDailyStatus(
        state: DailyState.inProgress,
        rounds: const [(4200, 4100), (4800, 4950)],
      ),
      'daily_in_progress_phone.png',
      size: const Size(390, 844),
    );
  });

  for (final (name, size) in const [
    ('daily_completed', Size(1440, 900)),
    ('daily_completed_phone', Size(390, 844)),
  ]) {
    testWidgets(name, (tester) async {
      await shoot(
        tester,
        makeDailyStatus(
          state: DailyState.completed,
          rounds: const [
            (4200, 4100),
            (4800, 4950),
            (1500, 2600),
            (0, 0),
            (5000, 3900),
          ],
          // 05:07:09 to the next daily.
          next: DateTime.utc(
            2026,
            11,
            18,
            12,
          ).add(const Duration(hours: 5, minutes: 7, seconds: 9)),
        ),
        '$name.png',
        size: size,
      );
    });
  }
}
