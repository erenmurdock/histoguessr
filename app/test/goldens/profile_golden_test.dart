@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/app/app_router.dart';

import '../features/play_setup/play_setup_test_env.dart';
import '../helpers/fake_auth_gateway.dart';
import '../helpers/fake_game_api.dart';
import '../helpers/golden_helpers.dart';

/// Profile page (A7.3) at 1536×730: with games and the empty state;
/// the phone page in full.
/// Regenerate ONLY this file:
/// `flutter test --update-goldens test/goldens/profile_golden_test.dart`.
void main() {
  setUpAll(loadGoldenFonts);

  PlayEnv env() => PlayEnv(
    authGateway: FakeAuthGateway(
      userId: 'perm-user-0001',
      anonymous: false,
      email: 'ada@example.com',
      name: 'Ada Lovelace',
    ),
    initialLocation: AppRoutes.profile,
  );

  testWidgets('profile_filled', (tester) async {
    final e = env();
    await e.open(tester, size: const Size(1536, 730));
    await precacheImages(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('profile_filled.png'),
    );
  });

  testWidgets('profile_phone', (tester) async {
    await env().open(tester, size: const Size(390, 1700));
    await precacheImages(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('profile_phone.png'),
    );
  });

  testWidgets('profile_empty', (tester) async {
    final e = env();
    e.api.overview = makeOverview(
      gamesPlayed: 0,
      averageScore: null,
      bestScore: null,
      dailyStreak: 0,
      recent: const [],
    );
    await e.open(tester, size: const Size(1536, 730));
    await precacheImages(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('profile_empty.png'),
    );
  });
}
