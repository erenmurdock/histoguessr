import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/admin_models.dart';
import 'package:histoguessr/core/widgets/admin_images_table.dart';
import 'package:histoguessr/core/widgets/app_button.dart';
import 'package:histoguessr/core/widgets/pool_badge.dart';
import 'package:histoguessr/core/widgets/pool_stat_card.dart';
import 'package:histoguessr/core/widgets/select_chip.dart';
import 'package:histoguessr/features/admin/admin_providers.dart';

import '../../helpers/fake_game_api.dart';
import 'admin_test_env.dart';

Finder chip(String label) => find.widgetWithText(SelectChip, label);

bool chipOn(WidgetTester tester, String label) =>
    tester.widget<SelectChip>(chip(label)).selected;

Future<AdminEnv> openPool(
  WidgetTester tester, {
  Size size = const Size(1440, 900),
  void Function(AdminEnv env)? setup,
}) async {
  final env = AdminEnv();
  setup?.call(env);
  await env.open(tester, size: size);
  await env.settleMore(tester);
  return env;
}

Future<void> tapChip(WidgetTester tester, AdminEnv env, String label) async {
  await tester.ensureVisible(chip(label));
  await tester.tap(chip(label));
  await env.settleMore(tester);
}

/// A server that holds [total] images and answers any filter with a page of
/// that size.
AdminImagePage Function(AdminImageQuery) pagesOf(int total) =>
    (q) => makeAdminPage(
      total: total,
      limit: q.limit,
      offset: q.offset,
      count: (total - q.offset).clamp(0, q.limit),
    );

Future<void> typeSearch(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
}

/// The "no value" dashes of the counters (a licence cell can show one too).
Finder dashes() =>
    find.descendant(of: find.byType(PoolStatCard), matching: find.text('–'));

void main() {
  group('counters', () {
    testWidgets('four cards with the numbers from admin_pool_stats', (
      tester,
    ) async {
      final env = await openPool(tester);
      expect(env.api.adminStatsCalls, 1);
      expect(find.byType(PoolStatCard), findsNWidgets(4));
      expect(find.text('Yayında / hedef'), findsOneWidget);
      expect(find.text('20'), findsOneWidget);
      expect(find.text('/ 300'), findsOneWidget);
      expect(find.text('Kontrolde'), findsWidgets);
      expect(find.text('5'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      expect(find.text('Günlük takvim dolu'), findsOneWidget);
      expect(find.text('7 gün'), findsOneWidget);
    });

    testWidgets('the target card has the bar, filled 20 of 300', (
      tester,
    ) async {
      await openPool(tester);
      final bars = find.descendant(
        of: find.byType(PoolStatCard),
        matching: find.byType(FractionallySizedBox),
      );
      expect(bars, findsOneWidget, reason: 'only the target card has a bar');
      expect(
        tester.widget<FractionallySizedBox>(bars).widthFactor,
        closeTo(20 / 300, 1e-9),
      );
      final card = tester.widget<PoolStatCard>(find.byType(PoolStatCard).first);
      expect(card.highlighted, isTrue);
      expect(
        tester
            .widgetList<PoolStatCard>(find.byType(PoolStatCard))
            .skip(1)
            .every((c) => !c.highlighted && c.progress == null),
        isTrue,
      );
    });

    testWidgets('a failed read leaves dashes; the list still works', (
      tester,
    ) async {
      final env = await openPool(
        tester,
        setup: (e) => e.api.adminStats = const NetworkError(),
      );
      expect(dashes(), findsNWidgets(4));
      expect(find.text('Toplam 3 kayıt'), findsOneWidget);
      expect(find.text('Görsel 1'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(env.api.adminStatsCalls, 1);
    });

    testWidgets('while the counters load there are dashes, then numbers', (
      tester,
    ) async {
      final gate = Completer<void>();
      final env = await openPool(
        tester,
        setup: (e) => e.api.adminStatsGate = gate,
      );
      expect(dashes(), findsNWidgets(4));
      expect(find.text('Görsel 1'), findsOneWidget);
      gate.complete();
      await env.settleMore(tester);
      expect(dashes(), findsNothing);
      expect(find.text('20'), findsOneWidget);
    });

    testWidgets('admin_required from the counters sends the visitor home', (
      tester,
    ) async {
      final env = await openPool(
        tester,
        setup: (e) => e.api.adminStats = const AdminRequired(),
      );
      expect(env.path, '/');
    });

    testWidgets('four columns on a wide page, gap 12', (tester) async {
      await openPool(tester);
      final r = [
        for (final c in tester.widgetList(find.byType(PoolStatCard)))
          tester.getRect(find.byWidget(c)),
      ];
      expect(r, hasLength(4));
      for (var i = 0; i < 3; i++) {
        expect(r[i].top, r[i + 1].top);
        expect(r[i + 1].left - r[i].right, closeTo(12, 0.01));
      }
      expect(r.map((e) => e.height).toSet(), hasLength(1));
    });

    testWidgets('two by two on a narrow page', (tester) async {
      await openPool(tester, size: const Size(360, 900));
      final r = [
        for (final c in tester.widgetList(find.byType(PoolStatCard)))
          tester.getRect(find.byWidget(c)),
      ];
      expect(r[0].top, r[1].top);
      expect(r[2].top, r[3].top);
      expect(r[2].top - r[0].bottom, closeTo(12, 0.01));
      expect(r[2].left, r[0].left);
      expect(r[1].left - r[0].right, closeTo(12, 0.01));
      expect(tester.takeException(), isNull);
    });
  });

  group('filters', () {
    testWidgets('first request: no filter, no query, offset 0', (tester) async {
      final env = await openPool(tester);
      expect(env.api.adminImageQueries, [
        (limit: 50, offset: 0, status: null, kind: null, query: null),
      ]);
      expect(chipOn(tester, 'Tüm durumlar'), isTrue);
      expect(chipOn(tester, 'Tüm türler'), isTrue);
    });

    testWidgets('the chips: all statuses, three statuses, all kinds, two', (
      tester,
    ) async {
      await openPool(tester);
      for (final t in [
        'Tüm durumlar',
        'Taslak',
        'Kontrolde',
        'Yayında',
        'Tüm türler',
        'Gerçek',
        'AI',
      ]) {
        expect(chip(t), findsOneWidget, reason: t);
      }
      expect(find.text('Duruma göre filtrele'), findsNothing);
    });

    testWidgets('each status chip asks for its own status', (tester) async {
      final env = await openPool(tester);
      for (final (label, status) in [
        ('Taslak', 'draft'),
        ('Kontrolde', 'review'),
        ('Yayında', 'published'),
        ('Tüm durumlar', null),
      ]) {
        await tapChip(tester, env, label);
        expect(env.api.adminImageQueries.last.status, status, reason: label);
        expect(chipOn(tester, label), isTrue, reason: label);
        for (final other in [
          'Taslak',
          'Kontrolde',
          'Yayında',
          'Tüm durumlar',
        ]) {
          if (other != label) {
            expect(chipOn(tester, other), isFalse, reason: '$label / $other');
          }
        }
      }
    });

    testWidgets('each kind chip asks for its own kind', (tester) async {
      final env = await openPool(tester);
      for (final (label, kind) in [
        ('Gerçek', 'real'),
        ('AI', 'ai'),
        ('Tüm türler', null),
      ]) {
        await tapChip(tester, env, label);
        expect(env.api.adminImageQueries.last.kind, kind, reason: label);
        expect(chipOn(tester, label), isTrue, reason: label);
      }
    });

    testWidgets('status, kind and search work together', (tester) async {
      final env = await openPool(tester);
      await tapChip(tester, env, 'Yayında');
      await tapChip(tester, env, 'Gerçek');
      await typeSearch(tester, 'galata');
      await tester.pump(adminSearchDebounce);
      await env.settleMore(tester);
      expect(env.api.adminImageQueries.last, (
        limit: 50,
        offset: 0,
        status: 'published',
        kind: 'real',
        query: 'galata',
      ));
      // A later chip keeps the search text and the other chip group.
      await tapChip(tester, env, 'Taslak');
      expect(env.api.adminImageQueries.last, (
        limit: 50,
        offset: 0,
        status: 'draft',
        kind: 'real',
        query: 'galata',
      ));
    });

    testWidgets('tapping the chip that is already on asks nothing', (
      tester,
    ) async {
      final env = await openPool(tester);
      final before = env.api.adminImageQueries.length;
      await tapChip(tester, env, 'Tüm durumlar');
      expect(env.api.adminImageQueries, hasLength(before));
    });

    testWidgets('a filter change returns to the first page', (tester) async {
      final env = await openPool(
        tester,
        setup: (e) => e.api.adminPageFor = pagesOf(120),
      );
      await tester.ensureVisible(find.text('Sonraki'));
      await tester.tap(find.text('Sonraki'));
      await env.settleMore(tester);
      expect(env.api.adminImageQueries.last.offset, 50);
      await tapChip(tester, env, 'Yayında');
      expect(env.api.adminImageQueries.last.offset, 0);
      await tester.ensureVisible(find.text('Sonraki'));
      await tester.tap(find.text('Sonraki'));
      await env.settleMore(tester);
      expect(env.api.adminImageQueries.last.offset, 50);
      await tapChip(tester, env, 'AI');
      expect(env.api.adminImageQueries.last, (
        limit: 50,
        offset: 0,
        status: 'published',
        kind: 'ai',
        query: null,
      ));
    });

    testWidgets('the total is the filtered total', (tester) async {
      final env = await openPool(
        tester,
        setup: (e) => e.api.adminPageFor = (q) {
          final total = q.status == 'draft' ? 2 : 3;
          return makeAdminPage(total: total, limit: q.limit, offset: q.offset);
        },
      );
      expect(find.text('Toplam 3 kayıt'), findsOneWidget);
      await tapChip(tester, env, 'Taslak');
      expect(find.text('Toplam 2 kayıt'), findsOneWidget);
    });

    testWidgets('no match: the empty text, filters and search stay', (
      tester,
    ) async {
      final env = await openPool(
        tester,
        setup: (e) => e.api.adminPageFor = (q) => q.status == 'review'
            ? makeAdminPage(total: 0, limit: q.limit, offset: q.offset)
            : makeAdminPage(limit: q.limit, offset: q.offset),
      );
      await typeSearch(tester, 'xyz');
      await tester.pump(adminSearchDebounce);
      await env.settleMore(tester);
      await tapChip(tester, env, 'Kontrolde');
      expect(find.text('Bu filtrelerle görsel yok.'), findsOneWidget);
      expect(find.byType(AdminImagesTable), findsNothing);
      expect(find.text('Toplam 0 kayıt'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'xyz',
        reason: 'the search text is not cleared',
      );
      expect(chipOn(tester, 'Kontrolde'), isTrue);
      // Leaving the empty filter brings the rows back.
      await tapChip(tester, env, 'Tüm durumlar');
      expect(find.text('Görsel 1'), findsOneWidget);
    });

    testWidgets('a server that refuses the query shows its message + retry', (
      tester,
    ) async {
      await openPool(
        tester,
        setup: (e) => e.api.adminImagesError = const InvalidQuery(),
      );
      expect(
        find.text('Arama metni geçersiz (en fazla 100 karakter).'),
        findsOneWidget,
      );
      expect(find.text('Tekrar dene'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget, reason: 'box stays');
      expect(chip('Yayında'), findsOneWidget, reason: 'chips stay');
    });

    testWidgets('an invalid_filter answer has its own message', (tester) async {
      await openPool(
        tester,
        setup: (e) => e.api.adminImagesError = const InvalidFilter(),
      );
      expect(find.text('Filtre geçersiz.'), findsOneWidget);
    });
  });

  group('search', () {
    testWidgets('waits 300 ms after the last key, then asks once', (
      tester,
    ) async {
      final env = await openPool(tester);
      final before = env.api.adminImageQueries.length;
      await typeSearch(tester, 'gal');
      await tester.pump(const Duration(milliseconds: 299));
      expect(env.api.adminImageQueries, hasLength(before), reason: '299 ms');
      await tester.pump(const Duration(milliseconds: 1));
      await env.settleMore(tester);
      expect(env.api.adminImageQueries, hasLength(before + 1));
      expect(env.api.adminImageQueries.last.query, 'gal');
    });

    testWidgets('keys inside the pause restart it: one request', (
      tester,
    ) async {
      final env = await openPool(tester);
      final before = env.api.adminImageQueries.length;
      await typeSearch(tester, 'g');
      await tester.pump(const Duration(milliseconds: 200));
      await typeSearch(tester, 'ga');
      await tester.pump(const Duration(milliseconds: 200));
      await typeSearch(tester, 'gal');
      await tester.pump(const Duration(milliseconds: 200));
      expect(env.api.adminImageQueries, hasLength(before));
      await tester.pump(const Duration(milliseconds: 100));
      await env.settleMore(tester);
      expect(env.api.adminImageQueries, hasLength(before + 1));
      expect(env.api.adminImageQueries.last.query, 'gal');
    });

    testWidgets('the text is trimmed; only spaces ask nothing', (tester) async {
      final env = await openPool(tester);
      final before = env.api.adminImageQueries.length;
      await typeSearch(tester, '   ');
      await tester.pump(adminSearchDebounce);
      await env.settleMore(tester);
      expect(env.api.adminImageQueries, hasLength(before));
      await typeSearch(tester, '  galata  ');
      await tester.pump(adminSearchDebounce);
      await env.settleMore(tester);
      expect(env.api.adminImageQueries.last.query, 'galata');
      // Spaces around the same word are the same search.
      final n = env.api.adminImageQueries.length;
      await typeSearch(tester, 'galata ');
      await tester.pump(adminSearchDebounce);
      await env.settleMore(tester);
      expect(env.api.adminImageQueries, hasLength(n));
    });

    testWidgets('special characters go to the server as typed', (tester) async {
      final env = await openPool(tester);
      await typeSearch(tester, '100%_a\\b');
      await tester.pump(adminSearchDebounce);
      await env.settleMore(tester);
      expect(env.api.adminImageQueries.last.query, '100%_a\\b');
    });

    testWidgets('clearing the box removes the filter', (tester) async {
      final env = await openPool(tester);
      await typeSearch(tester, 'gal');
      await tester.pump(adminSearchDebounce);
      await env.settleMore(tester);
      await typeSearch(tester, '');
      await tester.pump(adminSearchDebounce);
      await env.settleMore(tester);
      expect(env.api.adminImageQueries.last.query, isNull);
    });

    testWidgets('a new search returns to the first page', (tester) async {
      final env = await openPool(
        tester,
        setup: (e) => e.api.adminPageFor = pagesOf(120),
      );
      await tester.ensureVisible(find.text('Sonraki'));
      await tester.tap(find.text('Sonraki'));
      await env.settleMore(tester);
      expect(env.api.adminImageQueries.last.offset, 50);
      await typeSearch(tester, 'gal');
      await tester.pump(adminSearchDebounce);
      await env.settleMore(tester);
      expect(env.api.adminImageQueries.last.offset, 0);
      expect(env.api.adminImageQueries.last.query, 'gal');
    });

    testWidgets('the box takes at most 100 characters', (tester) async {
      final env = await openPool(tester);
      await typeSearch(tester, 'a' * 150);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        hasLength(adminQueryMaxLength),
      );
      await tester.pump(adminSearchDebounce);
      await env.settleMore(tester);
      expect(env.api.adminImageQueries.last.query, hasLength(100));
    });

    testWidgets('the box keeps its text and focus while the list reloads', (
      tester,
    ) async {
      final gate = Completer<void>();
      final env = await openPool(tester);
      await tester.tap(find.byType(TextField));
      await typeSearch(tester, 'gal');
      env.api.adminImagesGate = gate;
      await tester.pump(adminSearchDebounce);
      await tester.pump(const Duration(milliseconds: 50));
      // The table is replaced by the skeleton; the box is still the same one.
      expect(find.byType(AdminImagesTable), findsNothing);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, 'gal');
      expect(field.focusNode?.hasFocus ?? true, isTrue);
      gate.complete();
      await env.settleMore(tester);
      expect(find.text('Görsel 1'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'gal',
      );
    });

    testWidgets('leaving the page with a pending search is harmless', (
      tester,
    ) async {
      final env = await openPool(tester);
      final before = env.api.adminImageQueries.length;
      await typeSearch(tester, 'gal');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      expect(env.api.adminImageQueries, hasLength(before));
    });

    testWidgets('placeholder text and the hidden accessible name', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await openPool(tester);
      expect(find.text('Başlık, ID veya yer ara'), findsOneWidget);
      expect(find.bySemanticsLabel('Görsel ara'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('the box is 44 px high', (tester) async {
      await openPool(tester);
      expect(tester.getSize(find.byType(TextField)).height, 44);
    });
  });

  group('table', () {
    testWidgets('header: image, kind, years, country, era, licence, status', (
      tester,
    ) async {
      await openPool(tester);
      for (final t in [
        'GÖRSEL',
        'TÜR',
        'YIL ARALIĞI',
        'ÜLKE',
        'DÖNEM',
        'LİSANS',
        'DURUM',
      ]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
    });

    testWidgets('one row per image with the agreed cells', (tester) async {
      await openPool(tester);
      expect(find.text('Görsel 1'), findsOneWidget);
      expect(find.text('img-1000'), findsOneWidget, reason: 'short id');
      expect(find.text('TR'), findsNWidgets(3));
      expect(find.text('19. yüzyıl'), findsNWidgets(3));
      expect(find.text('CC0'), findsNWidgets(2), reason: 'the two real ones');
      expect(find.byType(Image), findsNWidgets(3), reason: 'one thumb each');
    });

    testWidgets('kind badges: real solid, AI dashed', (tester) async {
      await openPool(tester);
      expect(find.widgetWithText(PoolBadge, 'Gerçek'), findsNWidgets(2));
      expect(find.widgetWithText(PoolBadge, 'AI'), findsOneWidget);
    });

    testWidgets('status badges follow the status', (tester) async {
      await openPool(
        tester,
        setup: (e) => e.api.adminPageFor = (q) => AdminImagePage(
          total: 4,
          limit: q.limit,
          offset: 0,
          items: [
            makeAdminImage(id: 'a-0000001', status: 'published'),
            makeAdminImage(id: 'b-0000001', status: 'review'),
            makeAdminImage(id: 'c-0000001', status: 'draft', withAnswer: false),
            makeAdminImage(id: 'd-0000001', status: 'published'),
          ],
        ),
      );
      expect(find.widgetWithText(PoolBadge, 'Yayında'), findsNWidgets(2));
      expect(find.widgetWithText(PoolBadge, 'Kontrolde'), findsOneWidget);
      expect(find.widgetWithText(PoolBadge, 'Taslak'), findsOneWidget);
      expect(find.text('Cevap yok'), findsOneWidget);
    });

    testWidgets('"Düzenle" is on (A8.3c): one per row, each opens its image', (
      tester,
    ) async {
      await openPool(tester);
      final buttons = tester
          .widgetList<AppButton>(find.widgetWithText(AppButton, 'Düzenle'))
          .toList();
      expect(buttons, hasLength(3));
      expect(buttons.every((b) => b.onPressed != null), isTrue);
      // Each button names its image for screen readers.
      expect(
        buttons.map((b) => b.semanticLabel),
        everyElement(startsWith('Düzenle: ')),
      );
    });

    testWidgets('answers stay out of the table', (tester) async {
      await openPool(tester);
      for (final secret in [
        'SECRET PROMPT',
        'Galata',
        'İstanbul',
        '41.02',
        '28.97',
        'model',
        'https://example.org/a',
      ]) {
        expect(find.textContaining(secret), findsNothing, reason: secret);
      }
    });

    testWidgets('a row reads as one sentence for a screen reader', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await openPool(tester);
      expect(
        find.bySemanticsLabel(RegExp('Görsel 1, ID img-1000, Gerçek, .*CC0.*')),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('1440 px: no sideways scroll; 900 and 360 px: it scrolls', (
      tester,
    ) async {
      // Only the table's own scroll view (the narrow menu strip scrolls too).
      Finder sideways() => find.descendant(
        of: find.byType(AdminImagesTable),
        matching: find.byWidgetPredicate(
          (w) =>
              w is SingleChildScrollView &&
              w.scrollDirection == Axis.horizontal,
        ),
      );
      await openPool(tester);
      expect(sideways(), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await openPool(tester, size: const Size(900, 900));
      expect(sideways(), findsOneWidget);
      expect(
        tester.getSize(find.byType(AdminImagesTable)).width,
        lessThan(860),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await openPool(tester, size: const Size(360, 900));
      expect(sideways(), findsOneWidget);
    });
  });

  group('layout', () {
    for (final w in [360.0, 900.0, 1440.0]) {
      testWidgets('no overflow at ${w.toInt()} px, with data and filters', (
        tester,
      ) async {
        final env = await openPool(tester, size: Size(w, 900));
        await typeSearch(tester, 'galata');
        await tester.pump(adminSearchDebounce);
        await env.settleMore(tester);
        await tapChip(tester, env, 'Yayında');
        await tapChip(tester, env, 'AI');
        expect(tester.takeException(), isNull);
        expect(find.text('Görsel havuzu'), findsOneWidget);
        expect(find.byType(PoolStatCard), findsNWidgets(4));
        expect(chip('Tüm durumlar'), findsOneWidget);
        expect(find.text('Görsel 1'), findsOneWidget);
      });
    }

    testWidgets('no overflow at 360 px with an empty result and an error', (
      tester,
    ) async {
      final env = await openPool(
        tester,
        size: const Size(360, 900),
        setup: (e) =>
            e.api.adminPageFor = (q) =>
                makeAdminPage(total: 0, limit: q.limit, offset: q.offset),
      );
      expect(find.text('Bu filtrelerle görsel yok.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      env.api.adminImagesError = const NetworkError();
      await tapChip(tester, env, 'Taslak');
      expect(find.text('Tekrar dene'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the filter row wraps with 10 px gaps', (tester) async {
      await openPool(tester);
      final a = tester.getRect(chip('Tüm durumlar'));
      final b = tester.getRect(chip('Taslak'));
      expect(b.left - a.right, closeTo(10, 0.01));
      expect(a.height, greaterThanOrEqualTo(44));
    });
  });
}
