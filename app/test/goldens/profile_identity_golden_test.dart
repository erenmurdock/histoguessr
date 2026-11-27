@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/app/app_router.dart';

import '../features/play_setup/play_setup_test_env.dart';
import '../helpers/fake_auth_gateway.dart';
import '../helpers/fake_game_api.dart';
import '../helpers/golden_helpers.dart';

/// One-time nickname + avatar step (A11.0a), desktop 1440×1000 and phone
/// 390×844. Regenerate ONLY this file:
/// `flutter test --update-goldens test/goldens/profile_identity_golden_test.dart`.
void main() {
  setUpAll(loadGoldenFonts);

  PlayEnv env() {
    final e = PlayEnv(
      authGateway: FakeAuthGateway(
        userId: 'perm-user-0001',
        anonymous: false,
        email: 'ada@example.com',
        name: 'Ada Lovelace',
      ),
      initialLocation: '${AppRoutes.profileSetup}?donus=/oyna',
    );
    e.api.myProfile = makeMyProfile(
      displayName: 'Kâşif4821',
      avatarId: 5,
      needsSetup: true,
    );
    return e;
  }

  for (final (name, size) in [
    ('profile_setup_desktop', const Size(1440, 1000)),
    ('profile_setup_mobile', const Size(390, 844)),
  ]) {
    testWidgets(name, (tester) async {
      final e = env();
      await e.open(tester, size: size);
      await e.settle(tester);
      await precacheImages(tester);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('$name.png'),
      );
    });
  }
}
