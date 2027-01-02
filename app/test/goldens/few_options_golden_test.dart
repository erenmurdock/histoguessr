@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/play_setup/filter_availability_test.dart' show few;
import '../features/play_setup/play_setup_test_env.dart';
import '../features/room/room_test_env.dart';
import '../helpers/golden_helpers.dart';

/// R1: `/oyna` and `/oda` while two eras and the AI type have few photos.
/// Regenerate ONLY this file:
/// `flutter test --update-goldens test/goldens/few_options_golden_test.dart`.
void main() {
  setUpAll(loadGoldenFonts);

  Future<void> shot(WidgetTester tester, String name) async {
    await precacheImages(tester);
    await tester.pump(const Duration(milliseconds: 400));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('$name.png'));
  }

  for (final (kind, size) in const [
    ('desktop', Size(1536, 730)),
    ('phone', Size(390, 844)),
  ]) {
    testWidgets('r1_play_few_$kind', (tester) async {
      final env = PlayEnv(countsOptions: true);
      env.api.countFor = few({'ancient', 'medieval'});
      await env.open(tester, size: size);
      await shot(tester, 'r1_play_few_$kind');
    });

    testWidgets('r1_room_few_$kind', (tester) async {
      final env = RoomEnv(location: '/oda', countsOptions: true);
      env.api.countFor = few({'ancient', 'medieval'});
      await env.open(tester, size: size);
      await shot(tester, 'r1_room_few_$kind');
    });
  }
}
