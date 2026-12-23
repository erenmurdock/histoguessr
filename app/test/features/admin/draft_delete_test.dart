// A8.5: deleting draft images for good, from the pool (several at once) and
// from the form (one). The server decides; these tests check what the screens
// offer, ask, send and show.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/admin_models.dart';
import 'package:histoguessr/core/widgets/admin_check_cell.dart';
import 'package:histoguessr/core/widgets/admin_images_table.dart';
import 'package:histoguessr/core/widgets/admin_notice.dart';
import 'package:histoguessr/core/widgets/interactive_surface.dart';

import '../../helpers/fake_game_api.dart';
import '../../helpers/tap_target_audit.dart';
import 'admin_pool_test.dart' show tapChip;
import 'admin_test_env.dart';
import 'image_form/image_form_env.dart';
import 'image_form/image_form_test.dart'
    show appButton, buttonOf, existing, existingId, tall, tapButton;

/// Two drafts, one archived draft, one in review, one published.
AdminImagePage mixedPage(AdminImageQuery q) => AdminImagePage(
  total: 5,
  limit: q.limit,
  offset: 0,
  items: [
    makeAdminImage(id: 'draft-01', status: 'draft', title: 'Taslak bir'),
    makeAdminImage(id: 'draft-02', status: 'draft', title: 'Taslak iki'),
    makeAdminImage(
      id: 'arch-001',
      status: 'draft',
      title: 'Arşivlenmiş',
      archivedAt: DateTime.utc(2026, 11, 3),
    ),
    makeAdminImage(id: 'review-1', status: 'review', title: 'İncelemede'),
    makeAdminImage(id: 'publ-001', status: 'published', title: 'Yayında'),
  ],
);

Future<AdminEnv> openMixed(
  WidgetTester tester, {
  Size size = const Size(1440, 900),
}) async {
  final env = AdminEnv();
  env.api.adminPageFor = mixedPage;
  await env.open(tester, size: size);
  await env.settleMore(tester);
  return env;
}

Finder check(String label) => find.byWidgetPredicate(
  (w) => w is InteractiveSurface && w.semanticLabel == label,
);

Future<void> tapCheck(WidgetTester tester, AdminEnv env, String label) async {
  await tester.ensureVisible(check(label));
  await tester.tap(check(label));
  await env.settleMore(tester);
}

Future<void> tapLabel(WidgetTester tester, AdminEnv env, String label) async {
  await tester.ensureVisible(buttonOf(label));
  await tester.tap(buttonOf(label));
  await env.settleMore(tester);
}

Finder inDialog(String label) =>
    find.descendant(of: find.byType(Dialog), matching: buttonOf(label));

void main() {
  group('pool: who gets a checkbox', () {
    testWidgets('only draft rows that are not archived', (tester) async {
      await openMixed(tester);
      expect(check('Silinebilir taslakların hepsini seç'), findsOneWidget);
      expect(check('Taslak bir görselini seç'), findsOneWidget);
      expect(check('Taslak iki görselini seç'), findsOneWidget);
      expect(check('Arşivlenmiş görselini seç'), findsNothing);
      expect(check('İncelemede görselini seç'), findsNothing);
      expect(check('Yayında görselini seç'), findsNothing);
      // The other rows keep their empty cell: five rows, five cells + header.
      expect(find.byType(AdminCheckCell), findsNWidgets(6));
    });

    testWidgets('a page without drafts has no checkbox column at all', (
      tester,
    ) async {
      final env = AdminEnv();
      await env.open(tester);
      await env.settleMore(tester);
      expect(find.byType(AdminCheckCell), findsNothing);
      expect(buttonOf('Seçilenleri sil'), findsNothing);
    });

    testWidgets('the row object itself says deletable only for drafts', (
      tester,
    ) async {
      await openMixed(tester);
      final table = tester.widget<AdminImagesTable>(
        find.byType(AdminImagesTable),
      );
      expect(
        {
          for (final r in table.rows)
            if (r.deletable) r.id,
        },
        {'draft-01', 'draft-02'},
      );
    });
  });

  group('pool: selecting', () {
    testWidgets('a tick shows the bar; select all takes every draft', (
      tester,
    ) async {
      final env = await openMixed(tester);
      expect(buttonOf('Seçilenleri sil'), findsNothing);
      await tapCheck(tester, env, 'Taslak bir görselini seç');
      expect(find.text('1 seçili'), findsOneWidget);
      expect(buttonOf('Seçilenleri sil'), findsOneWidget);
      await tapCheck(tester, env, 'Silinebilir taslakların hepsini seç');
      expect(find.text('2 seçili'), findsOneWidget);
      // All selected: the header box clears them again.
      await tapCheck(tester, env, 'Silinebilir taslakların hepsini seç');
      expect(find.text('2 seçili'), findsNothing);
      expect(buttonOf('Seçilenleri sil'), findsNothing);
    });

    testWidgets('"clear selection" empties it', (tester) async {
      final env = await openMixed(tester);
      await tapCheck(tester, env, 'Taslak iki görselini seç');
      await tapLabel(tester, env, 'Seçimi temizle');
      expect(find.text('1 seçili'), findsNothing);
    });

    testWidgets('a new filter drops the selection', (tester) async {
      final env = await openMixed(tester);
      await tapCheck(tester, env, 'Taslak bir görselini seç');
      expect(find.text('1 seçili'), findsOneWidget);
      await tapChip(tester, env, 'Taslak');
      expect(find.text('1 seçili'), findsNothing);
    });
  });

  group('pool: deleting', () {
    testWidgets('asks first; "cancel" sends nothing', (tester) async {
      final env = await openMixed(tester);
      await tapCheck(tester, env, 'Silinebilir taslakların hepsini seç');
      await tapLabel(tester, env, 'Seçilenleri sil');
      expect(
        find.text('2 taslak kalıcı olarak silinecek. Geri alınamaz.'),
        findsOneWidget,
      );
      await tester.tap(inDialog('Vazgeç'));
      await env.settleMore(tester);
      expect(env.api.adminDeleteCalls, isEmpty);
      expect(find.text('2 seçili'), findsOneWidget);
    });

    testWidgets('confirm: one call with the ids, list + counters reload, '
        'cleanup is asked for, result is shown', (tester) async {
      final env = await openMixed(tester);
      final listCalls = env.api.adminImageQueries.length;
      final statsCalls = env.api.adminStatsCalls;
      await tapCheck(tester, env, 'Silinebilir taslakların hepsini seç');
      await tapLabel(tester, env, 'Seçilenleri sil');
      await tester.tap(inDialog('Kalıcı olarak sil'));
      await env.settleMore(tester);
      expect(env.api.adminDeleteCalls.single..sort(), ['draft-01', 'draft-02']);
      expect(env.api.adminImageQueries.length, greaterThan(listCalls));
      expect(env.api.adminStatsCalls, greaterThan(statsCalls));
      expect(env.cleanup.runs, 1);
      expect(find.text('2 taslak silindi.'), findsOneWidget);
      expect(find.text('2 seçili'), findsNothing, reason: 'selection cleared');
    });

    testWidgets('partial result names each reason once; no ids shown', (
      tester,
    ) async {
      final env = await openMixed(tester);
      env.api.adminDeleteResult = (ids) => const AdminDeleteResult(
        deleted: ['draft-01'],
        skipped: [AdminDeleteSkip(id: 'draft-02', code: 'image_not_deletable')],
        cleanupPending: 1,
      );
      await tapCheck(tester, env, 'Silinebilir taslakların hepsini seç');
      await tapLabel(tester, env, 'Seçilenleri sil');
      await tester.tap(inDialog('Kalıcı olarak sil'));
      await env.settleMore(tester);
      expect(
        find.textContaining('1 taslak silindi, 1 görsel silinemedi.'),
        findsOneWidget,
      );
      expect(find.textContaining('Yalnızca hiç yayınlanmamış'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AdminNotice),
          matching: find.textContaining('draft-0'),
        ),
        findsNothing,
      );
    });

    testWidgets('nothing deleted: no cleanup call', (tester) async {
      final env = await openMixed(tester);
      env.api.adminDeleteResult = (ids) => const AdminDeleteResult(
        deleted: [],
        skipped: [AdminDeleteSkip(id: 'draft-01', code: 'image_in_use')],
        cleanupPending: 0,
      );
      await tapCheck(tester, env, 'Taslak bir görselini seç');
      await tapLabel(tester, env, 'Seçilenleri sil');
      await tester.tap(inDialog('Kalıcı olarak sil'));
      await env.settleMore(tester);
      expect(find.textContaining('Hiçbir taslak silinemedi.'), findsOneWidget);
      expect(env.cleanup.runs, 0);
    });

    testWidgets('a call error is shown and the selection stays', (
      tester,
    ) async {
      final env = await openMixed(tester);
      env.api.adminDeleteError = const NetworkError();
      await tapCheck(tester, env, 'Taslak bir görselini seç');
      await tapLabel(tester, env, 'Seçilenleri sil');
      await tester.tap(inDialog('Kalıcı olarak sil'));
      await env.settleMore(tester);
      expect(env.cleanup.runs, 0);
      expect(find.text('1 seçili'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('a second tap while it runs is ignored', (tester) async {
      final env = await openMixed(tester);
      env.api.adminDeleteGate = Completer<void>();
      await tapCheck(tester, env, 'Taslak bir görselini seç');
      await tapLabel(tester, env, 'Seçilenleri sil');
      await tester.tap(inDialog('Kalıcı olarak sil'));
      await env.settleMore(tester);
      expect(buttonOf('Siliniyor…'), findsOneWidget);
      expect(appButton(tester, 'Siliniyor…').onPressed, isNull);
      env.api.adminDeleteGate!.complete();
      await env.settleMore(tester);
      expect(env.api.adminDeleteCalls.length, 1);
    });
  });

  group('pool: layout', () {
    for (final size in const [
      Size(360, 740),
      Size(390, 844),
      Size(768, 1024),
      Size(1440, 900),
    ]) {
      testWidgets('no overflow, targets >= 44 px at ${size.width.toInt()}', (
        tester,
      ) async {
        final env = await openMixed(tester, size: size);
        await tapCheck(tester, env, 'Taslak bir görselini seç');
        expect(tester.takeException(), isNull);
        expect(smallTapTargets(tester), isEmpty);
      });
    }
  });

  group('form: one draft', () {
    Future<FormEnv> open(WidgetTester tester, AdminImageDetail d) async {
      final env = FormEnv(initialLocation: existing);
      env.api.adminDetail = d;
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      return env;
    }

    testWidgets('the button exists only on a plain draft', (tester) async {
      await open(tester, makeAdminDetail());
      expect(buttonOf('Kalıcı olarak sil'), findsOneWidget);
    });

    for (final c in <(String, AdminImageDetail)>[
      ('review', makeAdminDetail(status: 'review')),
      ('published', makeAdminDetail(status: 'published')),
      ('archived', makeAdminDetail(archived: true)),
    ]) {
      testWidgets('no button on a ${c.$1} image', (tester) async {
        await open(tester, c.$2);
        expect(buttonOf('Kalıcı olarak sil'), findsNothing);
      });
    }

    testWidgets('no button on a new image', (tester) async {
      final env = FormEnv();
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      expect(buttonOf('Kalıcı olarak sil'), findsNothing);
    });

    testWidgets('confirm: server call, cleanup asked, back to the pool', (
      tester,
    ) async {
      final env = await open(tester, makeAdminDetail());
      await tapButton(tester, 'Kalıcı olarak sil');
      expect(
        find.text('1 taslak kalıcı olarak silinecek. Geri alınamaz.'),
        findsOneWidget,
      );
      await tester.tap(inDialog('Kalıcı olarak sil'));
      await env.settleMore(tester);
      expect(env.api.adminDeleteCalls, [
        [existingId],
      ]);
      expect(env.cleanup.runs, 1);
      expect(find.text('Görsel havuzu'), findsWidgets);
      expect(buttonOf('Kalıcı olarak sil'), findsNothing);
    });

    testWidgets('cancel sends nothing', (tester) async {
      final env = await open(tester, makeAdminDetail());
      await tapButton(tester, 'Kalıcı olarak sil');
      await tester.tap(inDialog('Vazgeç'));
      await env.settleMore(tester);
      expect(env.api.adminDeleteCalls, isEmpty);
      expect(buttonOf('Kalıcı olarak sil'), findsOneWidget);
    });

    testWidgets('a refusal stays on the form with the reason', (tester) async {
      final env = await open(tester, makeAdminDetail());
      env.api.adminDeleteResult = (ids) => AdminDeleteResult(
        deleted: const [],
        skipped: [AdminDeleteSkip(id: ids.first, code: 'image_not_deletable')],
        cleanupPending: 0,
      );
      await tapButton(tester, 'Kalıcı olarak sil');
      await tester.tap(inDialog('Kalıcı olarak sil'));
      await env.settleMore(tester);
      expect(find.textContaining('Yalnızca hiç yayınlanmamış'), findsOneWidget);
      expect(env.cleanup.runs, 0);
      expect(appButton(tester, 'Kalıcı olarak sil').onPressed, isNotNull);
    });
  });

  group('leaving while the delete runs (no unmounted ref)', () {
    testWidgets('pool: the cleanup is still asked for, no error', (
      tester,
    ) async {
      final env = await openMixed(tester);
      await tapCheck(tester, env, 'Silinebilir taslakların hepsini seç');
      await tapLabel(tester, env, 'Seçilenleri sil');
      env.api.adminDeleteGate = Completer<void>();
      await tester.tap(inDialog('Kalıcı olarak sil'));
      await env.settleMore(tester);
      env.router.go('/oyna');
      await env.settleMore(tester);
      env.api.adminDeleteGate!.complete();
      await env.settleMore(tester);
      expect(tester.takeException(), isNull);
      expect(env.cleanup.runs, 1);
      expect(env.path, '/oyna');
    });

    testWidgets('form: no error and no late jump back to the pool', (
      tester,
    ) async {
      final env = FormEnv(initialLocation: existing);
      env.api.adminDetail = makeAdminDetail();
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      await tapButton(tester, 'Kalıcı olarak sil');
      env.api.adminDeleteGate = Completer<void>();
      await tester.tap(inDialog('Kalıcı olarak sil'));
      await env.settleMore(tester);
      env.router.go('/oyna');
      await env.settleMore(tester);
      env.api.adminDeleteGate!.complete();
      await env.settleMore(tester);
      expect(tester.takeException(), isNull);
      expect(env.cleanup.runs, 1);
      expect(env.path, '/oyna');
    });
  });
}
