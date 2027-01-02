// R1: publishing several drafts of the pool at once. Every image goes through
// the same call as the form's "Publish" button; these tests check the order,
// what is locked meanwhile, and what is said about the refused ones.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/admin_models.dart';
import 'package:histoguessr/core/widgets/admin_progress_bar.dart';
import 'package:histoguessr/core/widgets/app_button.dart';
import 'package:histoguessr/core/widgets/select_chip.dart';
import 'package:histoguessr/features/admin/admin_images_screen.dart';

import '../../helpers/fake_game_api.dart';
import '../../helpers/tap_target_audit.dart';
import 'admin_test_env.dart';
import 'draft_delete_test.dart' show check, inDialog, tapCheck, tapLabel;
import 'image_form/image_form_test.dart' show buttonOf;

const _all = 'Taslakların hepsini seç';
const _publish = 'Seçilenleri yayınla';
const _delete = 'Seçilenleri sil';

/// Four drafts (revisions 1..4) and a published image; drafts that were
/// published are gone from the next reading.
Future<AdminEnv> openPool(
  WidgetTester tester, {
  Size size = const Size(1440, 900),
}) async {
  final env = AdminEnv();
  env.api.adminPageFor = (q) {
    final done = {
      for (final c in env.api.adminSetStatusCalls)
        if (!env.api.adminSetStatusErrors.containsKey(c.id)) c.id,
    };
    return AdminImagePage(
      total: 5,
      limit: q.limit,
      offset: 0,
      items: [
        for (var i = 1; i <= 4; i++)
          makeAdminImage(
            id: 'draft-0$i',
            status: done.contains('draft-0$i') ? 'published' : 'draft',
            title: 'Taslak $i',
            revision: i,
          ),
        makeAdminImage(id: 'publ-001', status: 'published', title: 'Yayında'),
      ],
    );
  };
  await env.open(tester, size: size);
  await env.settleMore(tester);
  return env;
}

Future<void> confirmPublish(WidgetTester tester, AdminEnv env) async {
  await tapLabel(tester, env, _publish);
  await tester.tap(inDialog('Yayınla'));
  await env.settleMore(tester);
}

List<String> _ids(AdminEnv env) => [
  for (final c in env.api.adminSetStatusCalls) c.id,
];

void main() {
  testWidgets('asks first, with a button that is not the red one', (
    tester,
  ) async {
    final env = await openPool(tester);
    await tapCheck(tester, env, _all);
    await tapLabel(tester, env, _publish);
    expect(find.text('Taslaklar yayınlansın mı?'), findsOneWidget);
    expect(find.textContaining('4 taslak sırayla'), findsOneWidget);
    expect(
      tester.widget<AppButton>(inDialog('Yayınla')).variant,
      isNot(AppButtonVariant.dangerText),
    );
    await tester.tap(inDialog('Vazgeç'));
    await env.settleMore(tester);
    expect(env.api.adminSetStatusCalls, isEmpty);
    expect(find.text('4 seçili'), findsOneWidget);
  });

  testWidgets('publishes in page order, each with its own revision, then '
      'reloads the list and the counters', (tester) async {
    final env = await openPool(tester);
    // Ticked in another order.
    await tapCheck(tester, env, 'Taslak 3 görselini seç');
    await tapCheck(tester, env, 'Taslak 1 görselini seç');
    final lists = env.api.calls.where((c) => c == 'adminListImages').length;
    final stats = env.api.calls.where((c) => c == 'adminPoolStats').length;
    await confirmPublish(tester, env);
    expect(env.api.adminSetStatusCalls, [
      (id: 'draft-01', revision: 1, status: 'published'),
      (id: 'draft-03', revision: 3, status: 'published'),
    ]);
    expect(
      env.api.calls.where((c) => c == 'adminListImages').length,
      lists + 1,
    );
    expect(env.api.calls.where((c) => c == 'adminPoolStats').length, stats + 1);
    expect(find.text('2 yayınlandı.'), findsOneWidget);
    expect(buttonOf(_publish), findsNothing, reason: 'nothing is ticked');
    expect(check('Taslak 1 görselini seç'), findsNothing);
    expect(check('Taslak 2 görselini seç'), findsOneWidget);
  });

  testWidgets('refused images are listed with their reasons and the others '
      'still go out', (tester) async {
    final env = await openPool(tester);
    env.api.adminSetStatusErrors.addAll({
      'draft-01': const AdminImageError('not_publishable', '55000'),
      'draft-03': const AdminImageError('stale_image', '55000'),
    });
    env.api.adminDetails['draft-01'] = makeAdminDetail(
      id: 'draft-01',
      publishProblems: const ['hints_missing', 'story_missing'],
    );
    await tapCheck(tester, env, _all);
    await confirmPublish(tester, env);
    expect(_ids(env), ['draft-01', 'draft-02', 'draft-03', 'draft-04']);
    // Only the one with publishing problems is read again.
    expect(env.api.adminGetCalls, ['draft-01']);
    expect(find.text('2 yayınlandı, 2 yayınlanamadı.'), findsOneWidget);
    Finder row(String id, Finder f) => find.descendant(
      of: find.byKey(ValueKey('publish-failure-$id')),
      matching: f,
    );
    expect(row('draft-01', find.text('Taslak 1')), findsOneWidget);
    expect(
      row(
        'draft-01',
        find.text('Tam 3 ipucu kartı gerekli · Türkçe hikâye eksik'),
      ),
      findsOneWidget,
    );
    expect(row('draft-03', find.text('Taslak 3')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('publish-failure-draft-02')),
      findsNothing,
    );
  });

  testWidgets('reasons that cannot be read leave the general text', (
    tester,
  ) async {
    final env = await openPool(tester);
    env.api.adminSetStatusErrors['draft-01'] = const AdminImageError(
      'not_publishable',
      '55000',
    );
    env.api.adminDetails['draft-01'] = const NetworkError();
    await tapCheck(tester, env, 'Taslak 1 görselini seç');
    await confirmPublish(tester, env);
    expect(find.text('0 yayınlandı, 1 yayınlanamadı.'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('publish-failure-draft-01')),
      findsOneWidget,
    );
  });

  testWidgets('a network error ends the run; the rest stays ticked', (
    tester,
  ) async {
    final env = await openPool(tester);
    env.api.adminSetStatusErrors['draft-02'] = const NetworkError();
    await tapCheck(tester, env, _all);
    await confirmPublish(tester, env);
    expect(_ids(env), ['draft-01', 'draft-02']);
    expect(
      find.textContaining('3 görsel denenmedi, seçili kaldı.'),
      findsOneWidget,
    );
    expect(find.text('3 seçili'), findsOneWidget);
  });

  testWidgets('losing the admin role leaves the panel', (tester) async {
    final env = await openPool(tester);
    env.api.adminSetStatusErrors['draft-01'] = const AdminRequired();
    await tapCheck(tester, env, _all);
    await confirmPublish(tester, env);
    expect(_ids(env), ['draft-01']);
    expect(find.byType(AdminImagesScreen), findsNothing);
  });

  testWidgets('a lost second factor stops the run and asks the gate again', (
    tester,
  ) async {
    final env = await openPool(tester);
    env.api.adminSetStatusErrors['draft-01'] = const MfaRequired();
    env.api.adminStatus = AdminEnv.adminAal1;
    await tapCheck(tester, env, _all);
    await confirmPublish(tester, env);
    expect(_ids(env), ['draft-01']);
    expect(find.byType(AdminImagesScreen), findsNothing);
  });

  testWidgets('while it runs: progress, everything locked, and Stop finishes '
      'the current image only', (tester) async {
    final env = await openPool(tester);
    final gate = env.api.adminSetStatusGate = Completer<void>();
    await tapCheck(tester, env, _all);
    await confirmPublish(tester, env);
    expect(find.byType(AdminProgressBar), findsOneWidget);
    expect(find.text('0 / 4'), findsOneWidget);
    expect(buttonOf(_publish), findsNothing);
    expect(buttonOf(_delete), findsNothing);
    for (final chip in tester.widgetList<SelectChip>(find.byType(SelectChip))) {
      expect(chip.onTap, isNull, reason: chip.label);
    }
    // A locked box: tapping changes nothing.
    await tester.tap(check('Taslak 2 görselini seç'), warnIfMissed: false);
    await tester.enterText(find.byType(TextField), 'galata');
    await tester.pump(const Duration(milliseconds: 400));
    expect(env.api.calls.where((c) => c == 'adminListImages'), hasLength(1));

    await tester.tap(buttonOf('Durdur'));
    await tester.pump();
    expect(find.textContaining('Durduruluyor'), findsOneWidget);
    gate.complete();
    await env.settleMore(tester);
    expect(_ids(env), ['draft-01']);
    expect(
      find.text('1 yayınlandı. 3 görsel denenmedi, seçili kaldı.'),
      findsOneWidget,
    );
    expect(find.text('3 seçili'), findsOneWidget);
    // The text typed meanwhile is searched for now.
    await tester.pump(const Duration(milliseconds: 400));
    await env.settleMore(tester);
    expect(env.api.calls.where((c) => c == 'adminListImages'), hasLength(3));
  });

  testWidgets('leaving the page stops before the next image', (tester) async {
    final env = await openPool(tester);
    final gate = env.api.adminSetStatusGate = Completer<void>();
    await tapCheck(tester, env, _all);
    await confirmPublish(tester, env);
    await tester.tap(find.text('Yeni görsel'));
    await env.settleMore(tester);
    expect(find.byType(AdminImagesScreen), findsNothing);
    gate.complete();
    await env.settleMore(tester);
    expect(_ids(env), ['draft-01']);
    expect(tester.takeException(), isNull);
  });

  group('looks', () {
    for (final width in const [360.0, 390.0, 768.0, 1440.0]) {
      testWidgets('${width.toInt()}: bar, progress and result fit', (
        tester,
      ) async {
        final env = await openPool(tester, size: Size(width, 900));
        await tapCheck(tester, env, _all);
        final publish = buttonOf(_publish);
        final delete = buttonOf(_delete);
        expect(
          tester.widget<AppButton>(publish).variant,
          AppButtonVariant.primary,
        );
        expect(
          tester.widget<AppButton>(delete).variant,
          AppButtonVariant.dangerText,
        );
        final p = tester.getRect(publish);
        final d = tester.getRect(delete);
        if (width >= 1000) {
          expect(d.left - p.right, greaterThan(200), reason: 'far apart');
        }
        if (width < 600) {
          expect(d.top, greaterThanOrEqualTo(p.bottom), reason: 'own line');
        }
        expect(smallTapTargets(tester), isEmpty);

        env.api.adminSetStatusErrors['draft-02'] = const AdminImageError(
          'not_publishable',
          '55000',
        );
        env.api.adminDetails['draft-02'] = makeAdminDetail(
          id: 'draft-02',
          publishProblems: const [
            'answer_missing',
            'hints_missing',
            'story_missing',
            'resolution_too_low',
            'license_not_allowed',
          ],
        );
        final gate = env.api.adminSetStatusGate = Completer<void>();
        await confirmPublish(tester, env);
        expect(smallTapTargets(tester), isEmpty);
        expect(tester.takeException(), isNull);
        gate.complete();
        await env.settleMore(tester);
        expect(find.text('3 yayınlandı, 1 yayınlanamadı.'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
