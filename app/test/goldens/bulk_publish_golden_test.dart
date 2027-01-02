@Tags(['golden'])
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';

import '../features/admin/bulk_publish_test.dart' show confirmPublish, openPool;
import '../features/admin/draft_delete_test.dart' show tapCheck;
import '../helpers/fake_game_api.dart';
import '../helpers/golden_helpers.dart';

/// R1: publishing several drafts: the bar, a run under way, the result.
/// Regenerate ONLY this file:
/// `flutter test --update-goldens test/goldens/bulk_publish_golden_test.dart`.
void main() {
  setUpAll(loadGoldenFonts);

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('$name.png'));
  }

  for (final (kind, size) in const [
    ('desktop', Size(1440, 900)),
    ('phone', Size(390, 1100)),
  ]) {
    testWidgets('r1_publish_$kind', (tester) async {
      final env = await openPool(tester, size: size);
      await tapCheck(tester, env, 'Taslakların hepsini seç');
      await shot(tester, 'r1_publish_bar_$kind');

      env.api.adminSetStatusErrors['draft-02'] = const AdminImageError(
        'not_publishable',
        '55000',
      );
      env.api.adminDetails['draft-02'] = makeAdminDetail(
        id: 'draft-02',
        publishProblems: const ['hints_missing', 'story_missing'],
      );
      final gate = env.api.adminSetStatusGate = Completer<void>();
      await confirmPublish(tester, env);
      await shot(tester, 'r1_publish_running_$kind');
      gate.complete();
      await env.settleMore(tester);
      await shot(tester, 'r1_publish_result_$kind');
    });
  }
}
