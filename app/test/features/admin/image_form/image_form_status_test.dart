import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/admin_models.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/widgets/admin_file_checks_card.dart';

import '../../../helpers/fake_game_api.dart';
import '../../../helpers/tap_target_audit.dart';
import 'image_form_env.dart';
import 'image_form_test.dart'
    show
        appButton,
        buttonOf,
        existing,
        existingId,
        inputOf,
        tall,
        tapButton,
        typeInto;

Future<FormEnv> openWith(
  WidgetTester tester,
  AdminImageDetail Function() seed, {
  Size size = tall,
}) async {
  final env = FormEnv(initialLocation: existing);
  env.api.adminDetail = seed();
  await env.open(tester, size: size);
  await env.settleMore(tester);
  return env;
}

const List<String> all6 = [
  'hints_missing',
  'story_missing',
  'resolution_too_low',
];

Finder get _publishCard => find.byWidgetPredicate(
  (w) => w is AdminFileChecksCard && w.title == 'Yayın kontrolü',
);

bool _enabled(WidgetTester tester, String label) =>
    appButton(tester, label).onPressed != null;

void main() {
  group('status buttons per state', () {
    testWidgets('draft: save, review, publish, archive; no "to draft"', (
      tester,
    ) async {
      await openWith(tester, () => makeAdminDetail());
      expect(buttonOf('Taslak olarak kaydet'), findsOneWidget);
      expect(buttonOf('Kontrole gönder'), findsOneWidget);
      expect(buttonOf('Yayınla'), findsOneWidget);
      expect(buttonOf('Arşivle'), findsOneWidget);
      expect(buttonOf('Taslağa al'), findsNothing);
    });

    testWidgets('review: "to draft" replaces "send for review"', (
      tester,
    ) async {
      await openWith(tester, () => makeAdminDetail(status: 'review'));
      expect(buttonOf('Taslağa al'), findsOneWidget);
      expect(buttonOf('Kontrole gönder'), findsNothing);
      expect(buttonOf('Yayınla'), findsOneWidget);
    });

    testWidgets('published: no publish button, take down + archive', (
      tester,
    ) async {
      await openWith(tester, () => makeAdminDetail(status: 'published'));
      expect(buttonOf('Yayınla'), findsNothing);
      expect(buttonOf('Taslağa al'), findsOneWidget);
      expect(buttonOf('Arşivle'), findsOneWidget);
      expect(buttonOf('Kontrole gönder'), findsNothing);
    });

    testWidgets('published in a daily: take down and archive are off, with '
        'a visible reason', (tester) async {
      await openWith(
        tester,
        () => makeAdminDetail(status: 'published', dailyLocked: true),
      );
      expect(_enabled(tester, 'Taslağa al'), isFalse);
      expect(_enabled(tester, 'Arşivle'), isFalse);
      expect(
        find.text('Bugünkü ya da gelecek bir günlükte; yayından alınamaz.'),
        findsOneWidget,
      );
    });

    testWidgets('archived: only the restore button, read only, with notice', (
      tester,
    ) async {
      await openWith(tester, () => makeAdminDetail(archived: true));
      expect(buttonOf('Taslağa al (geri yükle)'), findsOneWidget);
      expect(buttonOf('Kontrole gönder'), findsNothing);
      expect(buttonOf('Yayınla'), findsNothing);
      expect(buttonOf('Arşivle'), findsNothing);
      expect(buttonOf('Taslak olarak kaydet'), findsNothing);
      expect(find.byKey(const ValueKey('archived-notice')), findsOneWidget);
      expect(find.text('Arşivde'), findsWidgets); // badge
      final title = tester.widget<TextField>(inputOf('Başlık'));
      expect(title.enabled, isFalse);
    });

    testWidgets('a new image has no working status buttons', (tester) async {
      final env = FormEnv();
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      expect(appButton(tester, 'Kontrole gönder').onPressed, isNull);
      expect(appButton(tester, 'Yayınla').onPressed, isNull);
      expect(buttonOf('Arşivle'), findsNothing);
      expect(_publishCard, findsNothing);
    });
  });

  group('transitions send the right RPC parameters', () {
    testWidgets('draft -> review', (tester) async {
      final env = await openWith(tester, () => makeAdminDetail(revision: 7));
      await tapButton(tester, 'Kontrole gönder');
      await env.settleMore(tester);
      expect(env.api.adminSetStatusCalls.single, (
        id: existingId,
        revision: 7,
        status: 'review',
      ));
      expect(find.text('Durum güncellendi.'), findsOneWidget);
      // The page follows the new revision and state.
      expect(buttonOf('Taslağa al'), findsOneWidget);
    });

    testWidgets('review -> draft needs no confirmation (not published)', (
      tester,
    ) async {
      final env = await openWith(
        tester,
        () => makeAdminDetail(status: 'review', revision: 4),
      );
      await tapButton(tester, 'Taslağa al');
      await env.settleMore(tester);
      expect(env.api.adminSetStatusCalls.single.status, 'draft');
      expect(env.api.adminSetStatusCalls.single.revision, 4);
    });

    testWidgets('draft with no problems -> published', (tester) async {
      final env = await openWith(tester, () => makeAdminDetail(revision: 2));
      await tapButton(tester, 'Yayınla');
      await env.settleMore(tester);
      expect(env.api.adminSetStatusCalls.single, (
        id: existingId,
        revision: 2,
        status: 'published',
      ));
      expect(buttonOf('Yayınla'), findsNothing);
    });

    testWidgets('draft -> archived asks first (cancel = no call)', (
      tester,
    ) async {
      final env = await openWith(tester, () => makeAdminDetail());
      await tapButton(tester, 'Arşivle');
      await env.settleMore(tester);
      expect(find.text('Görsel arşivlensin mi?'), findsOneWidget);
      await tester.tap(buttonOf('Vazgeç'));
      await env.settleMore(tester);
      expect(env.api.adminSetStatusCalls, isEmpty);

      await tapButton(tester, 'Arşivle');
      await env.settleMore(tester);
      await tester.tap(
        find.descendant(of: find.byType(Dialog), matching: buttonOf('Arşivle')),
      );
      await env.settleMore(tester);
      expect(env.api.adminSetStatusCalls.single.status, 'archived');
      expect(buttonOf('Taslağa al (geri yükle)'), findsOneWidget);
    });

    testWidgets('published -> draft and -> archived warn that it leaves the '
        'game', (tester) async {
      final env = await openWith(
        tester,
        () => makeAdminDetail(status: 'published', revision: 9),
      );
      await tapButton(tester, 'Taslağa al');
      await env.settleMore(tester);
      expect(find.text('Görsel yayından alınsın mı?'), findsOneWidget);
      expect(find.textContaining('oyundan kalkar'), findsOneWidget);
      await tester.tap(buttonOf('Vazgeç'));
      await env.settleMore(tester);
      expect(env.api.adminSetStatusCalls, isEmpty);

      await tapButton(tester, 'Arşivle');
      await env.settleMore(tester);
      expect(find.textContaining('şu an yayında'), findsOneWidget);
      await tester.tap(buttonOf('Vazgeç'));
      await env.settleMore(tester);
      expect(env.api.adminSetStatusCalls, isEmpty);

      await tapButton(tester, 'Taslağa al');
      await env.settleMore(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: buttonOf('Taslağa al'),
        ),
      );
      await env.settleMore(tester);
      expect(env.api.adminSetStatusCalls.single, (
        id: existingId,
        revision: 9,
        status: 'draft',
      ));
    });

    testWidgets('archived -> draft restores without a dialog', (tester) async {
      final env = await openWith(
        tester,
        () => makeAdminDetail(archived: true, revision: 5),
      );
      await tapButton(tester, 'Taslağa al (geri yükle)');
      await env.settleMore(tester);
      expect(env.api.adminSetStatusCalls.single, (
        id: existingId,
        revision: 5,
        status: 'draft',
      ));
      expect(buttonOf('Kontrole gönder'), findsOneWidget);
      expect(find.byKey(const ValueKey('archived-notice')), findsNothing);
    });

    testWidgets('server refusals show on the page', (tester) async {
      final env = await openWith(tester, () => makeAdminDetail());
      env.api.adminSetStatusError = const AdminImageError(
        'not_publishable',
        '55000',
      );
      await tapButton(tester, 'Yayınla');
      await env.settleMore(tester);
      expect(find.textContaining('yayın koşullarını'), findsOneWidget);
      expect(buttonOf('Yayınla'), findsOneWidget);

      env.api.adminSetStatusError = const AdminImageError(
        'image_in_daily',
        '55000',
      );
      await tapButton(tester, 'Arşivle');
      await env.settleMore(tester);
      await tester.tap(
        find.descendant(of: find.byType(Dialog), matching: buttonOf('Arşivle')),
      );
      await env.settleMore(tester);
      expect(find.textContaining('günlük'), findsWidgets);
    });
  });

  group('publish is closed with a visible reason', () {
    testWidgets('server problems: button off, first two reasons in text', (
      tester,
    ) async {
      await openWith(
        tester,
        () => makeAdminDetail(
          publishProblems: ['hints_missing', 'story_missing', 'answer_missing'],
        ),
      );
      expect(_enabled(tester, 'Yayınla'), isFalse);
      final note = tester.widget<Text>(
        find.byKey(const ValueKey('publish-blocked-note')),
      );
      expect(note.data, startsWith('Yayınlamak için: '));
      expect(note.data, contains('Tam 3 ipucu kartı gerekli'));
      expect(note.data, contains('Türkçe hikâye eksik'));
      expect(note.data, contains('(+1)'));
    });

    testWidgets('unsaved changes close publish and ask to save', (
      tester,
    ) async {
      final env = await openWith(tester, () => makeAdminDetail());
      await typeInto(tester, 'Başlık', 'Başka bir ad');
      expect(_enabled(tester, 'Yayınla'), isFalse);
      expect(
        find.text('Yayınlamadan önce değişiklikleri taslak olarak kaydet.'),
        findsOneWidget,
      );
      // Review stays pressable, but only to explain: nothing is sent or saved.
      await tapButton(tester, 'Kontrole gönder');
      await env.settleMore(tester);
      expect(find.text('Önce kaydet'), findsOneWidget);
      await tester.tap(buttonOf('Tamam'));
      await env.settleMore(tester);
      expect(env.api.adminSetStatusCalls, isEmpty);
      expect(env.api.adminUpdates, isEmpty);
    });
  });

  group('publish check card', () {
    testWidgets('lists the rules of a real photo; met = check, failed = '
        'cross with the reason', (tester) async {
      await openWith(tester, () => makeAdminDetail(publishProblems: all6));
      final card = tester.widget<AdminFileChecksCard>(_publishCard);
      expect(card.checks, hasLength(6));
      final byText = {for (final c in card.checks) c.text: c.ok};
      expect(byText['Tam 3 ipucu kartı gerekli'], isFalse);
      expect(byText['Türkçe hikâye eksik'], isFalse);
      expect(byText['Çözünürlük düşük: uzun kenar 1600 px\'ten az'], isFalse);
      expect(byText['Cevap (yıl, konum, kaynak) kaydedilmiş'], isTrue);
      expect(
        byText['Lisans izin verilenlerden (Public Domain, CC0, CC BY, CC BY-SA)'],
        isTrue,
      );
      expect(card.note, isNull);
    });

    testWidgets('an AI image lists the historical checks, not the licence', (
      tester,
    ) async {
      await openWith(
        tester,
        () => makeAdminDetail(
          kind: 'ai',
          publishProblems: ['ai_checks_missing'],
          answerJson: {
            'year_min': 1900,
            'year_max': 1900,
            'lat': 41.0,
            'lng': 29.0,
            'acceptance_radius_km': 5,
            'location_label_tr': 'Yer',
            'location_label_en': 'Place',
            'result_title_tr': 'Başlık',
            'result_title_en': 'Title',
            'source_url': null,
            'author': null,
            'license': null,
            'source_name': null,
            'ai_model': 'm',
            'ai_prompt': 'p',
            'ai_generated_on': '2026-01-01',
            'story_tr': null,
            'story_en': null,
            'story_source_url': null,
            'theme_tags': <String>[],
          },
        ),
      );
      final card = tester.widget<AdminFileChecksCard>(_publishCard);
      final texts = card.checks.map((c) => c.text);
      expect(texts, contains('Tarihsel kontrollerin üçü de işaretlenmeli'));
      expect(texts.any((t) => t.startsWith('Lisans')), isFalse);
    });

    testWidgets('unsaved changes add the "saved version" note', (tester) async {
      await openWith(tester, () => makeAdminDetail());
      await typeInto(tester, 'Başlık', 'Değişti');
      final card = tester.widget<AdminFileChecksCard>(_publishCard);
      expect(
        card.note,
        'Kaydedilmiş hâle göre; kaydedilmemiş değişiklikler sayılmaz.',
      );
    });
  });

  group('conflict', () {
    testWidgets('a status change on a stale image shows the conflict box; '
        'reload asks first when there are unsaved edits', (tester) async {
      final env = await openWith(tester, () => makeAdminDetail());
      env.api.adminSetStatusError = const AdminImageError(
        'stale_image',
        '55000',
      );
      await tapButton(tester, 'Kontrole gönder');
      await env.settleMore(tester);
      expect(find.byKey(const ValueKey('conflict-notice')), findsOneWidget);
      final loads = env.api.adminGetCalls.length;
      env.api.adminSetStatusError = null;
      // No unsaved edits: reload goes straight through.
      await tester.tap(buttonOf('Yeniden yükle'));
      await env.settleMore(tester);
      expect(env.api.adminGetCalls.length, loads + 1);
      expect(find.byKey(const ValueKey('conflict-notice')), findsNothing);
    });

    testWidgets('cancelling the reload keeps the typed values', (tester) async {
      final env = await openWith(tester, () => makeAdminDetail());
      env.api.adminWriteError = const AdminImageError('stale_image', '55000');
      await typeInto(tester, 'Başlık', 'Yazdığım');
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      final loads = env.api.adminGetCalls.length;
      await tester.tap(buttonOf('Yeniden yükle'));
      await env.settleMore(tester);
      expect(find.text('Yeniden yüklensin mi?'), findsOneWidget);
      await tester.tap(buttonOf('Vazgeç'));
      await env.settleMore(tester);
      expect(env.api.adminGetCalls.length, loads);
      expect(
        tester.widget<TextField>(inputOf('Başlık')).controller!.text,
        'Yazdığım',
      );
    });
  });

  group('locked look', () {
    testWidgets('every core field of a published image looks the same', (
      tester,
    ) async {
      await openWith(tester, () => makeAdminDetail(status: 'published'));
      for (final label in ['En erken yıl', 'En geç yıl', 'Enlem', 'Boylam']) {
        final field = tester.widget<TextField>(inputOf(label));
        expect(field.enabled, isFalse, reason: label);
        expect(field.style?.color, AppColors.textMuted, reason: label);
        expect(
          field.decoration?.fillColor,
          AppColors.surfaceRaised,
          reason: label,
        );
      }
      // The explanation shows once.
      expect(
        find.text('Değiştirmek için arşivle ve yenisini ekle.'),
        findsOneWidget,
      );
      // Free text stays editable.
      expect(tester.widget<TextField>(inputOf('Başlık')).enabled, isTrue);
    });

    testWidgets('an open field is not muted', (tester) async {
      await openWith(tester, () => makeAdminDetail());
      final field = tester.widget<TextField>(inputOf('Enlem'));
      expect(field.enabled, isTrue);
      expect(field.style?.color, AppColors.textPrimary);
    });
  });

  group('ratio warning in the file checks', () {
    testWidgets('a portrait file warns but does not block anything', (
      tester,
    ) async {
      await openWith(tester, () => makeAdminDetail(width: 1000, height: 1600));
      final card = tester.widget<AdminFileChecksCard>(
        find.byWidgetPredicate(
          (w) => w is AdminFileChecksCard && w.title == 'Dosya kontrolleri',
        ),
      );
      final warn = card.checks.last;
      expect(warn.ok, isFalse);
      expect(warn.text, contains('3:2'));
      expect(warn.text, contains('%42'));
      expect(_enabled(tester, 'Kontrole gönder'), isTrue);
    });

    testWidgets('a 3:2 file passes', (tester) async {
      await openWith(tester, () => makeAdminDetail());
      final card = tester.widget<AdminFileChecksCard>(
        find.byWidgetPredicate(
          (w) => w is AdminFileChecksCard && w.title == 'Dosya kontrolleri',
        ),
      );
      expect(card.checks.last.ok, isTrue);
    });
  });

  group('windows', () {
    for (final size in const [
      Size(360, 740),
      Size(390, 844),
      Size(768, 1024),
      Size(1440, 900),
    ]) {
      testWidgets(
        '${size.width.toInt()}x${size.height.toInt()}: no overflow, targets '
        '>= 44 px, in each state',
        (tester) async {
          for (final detail in [
            makeAdminDetail(publishProblems: all6),
            makeAdminDetail(status: 'published', dailyLocked: true),
            makeAdminDetail(archived: true),
          ]) {
            final env = FormEnv(initialLocation: existing);
            env.api.adminDetail = detail;
            await env.open(tester, size: size);
            await env.settleMore(tester);
            expect(tester.takeException(), isNull);
            expect(smallTapTargets(tester), isEmpty);
          }
        },
      );
    }
  });
}
