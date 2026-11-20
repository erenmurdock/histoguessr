@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/models/admin_models.dart';
import 'package:histoguessr/core/widgets/select_chip.dart';

import '../features/admin/admin_test_env.dart';
import '../helpers/fake_game_api.dart';
import '../helpers/golden_helpers.dart';

/// Admin image pool (A8.2b): counters, search + filters and the table, at
/// 1440×900; the empty result and the narrow (360 px) page as well.
/// Regenerate ONLY this file:
/// `flutter test --update-goldens test/goldens/admin_pool_golden_test.dart`.
AdminImagePage _pool(AdminImageQuery q) {
  final items = [
    makeAdminImage(
      id: 'a1b2c3d4-0001',
      title: 'Galata Köprüsü, 1905',
      yearMin: 1903,
      yearMax: 1907,
    ),
    makeAdminImage(
      id: 'b2c3d4e5-0002',
      title: 'Atina Akropolü, MÖ 440',
      kind: 'ai',
      status: 'review',
      yearMin: -450,
      yearMax: -430,
    ),
    makeAdminImage(
      id: 'c3d4e5f6-0003',
      title: 'Sultanahmet Meydanı',
      status: 'draft',
      withAnswer: false,
      hints: 0,
    ),
    makeAdminImage(
      id: 'd4e5f6a7-0004',
      title: 'Kapalıçarşı girişi',
      yearMin: 1890,
      yearMax: 1890,
    ),
    makeAdminImage(
      id: 'e5f6a7b8-0005',
      title: 'Roma Forumu, rekonstrüksiyon',
      kind: 'ai',
      yearMin: 100,
      yearMax: 150,
    ),
  ];
  return AdminImagePage(
    total: items.length,
    limit: q.limit,
    offset: q.offset,
    items: items,
  );
}

/// The thumbnails decode on a real clock: wait for them so the picture does
/// not depend on timing.
Future<void> _settleImages(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 300)),
  );
  await tester.pump();
}

void main() {
  setUpAll(loadGoldenFonts);

  testWidgets('admin_pool', (tester) async {
    final env = AdminEnv();
    env.api.adminPageFor = _pool;
    await env.open(tester);
    await env.settleMore(tester);
    await _settleImages(tester);
    expect(find.text('Görsel havuzu'), findsOneWidget);
    expect(find.text('Galata Köprüsü, 1905'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('admin_pool.png'),
    );
  });

  testWidgets('admin_pool_empty', (tester) async {
    final env = AdminEnv();
    env.api.adminPageFor = (q) => q.status == 'review'
        ? AdminImagePage(total: 0, limit: q.limit, offset: 0, items: const [])
        : _pool(q);
    await env.open(tester);
    await env.settleMore(tester);
    final chip = find.widgetWithText(SelectChip, 'Kontrolde');
    await tester.tap(chip);
    await env.settleMore(tester);
    expect(find.text('Bu filtrelerle görsel yok.'), findsOneWidget);
    await _settleImages(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('admin_pool_empty.png'),
    );
  });

  testWidgets('admin_pool_narrow', (tester) async {
    final env = AdminEnv();
    env.api.adminPageFor = _pool;
    await env.open(tester, size: const Size(360, 900));
    await env.settleMore(tester);
    await _settleImages(tester);
    expect(find.text('Görsel havuzu'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('admin_pool_narrow.png'),
    );
  });
}
