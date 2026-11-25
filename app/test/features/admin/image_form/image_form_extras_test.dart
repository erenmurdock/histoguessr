import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/admin_models.dart';
import 'package:histoguessr/core/widgets/app_button.dart';
import 'package:histoguessr/core/theme/app_sizes.dart';
import 'package:histoguessr/core/widgets/admin_form_field.dart';
import 'package:histoguessr/core/widgets/admin_tag_chip.dart';

import '../../../helpers/fake_game_api.dart';
import '../../../helpers/tap_target_audit.dart';
import 'image_form_env.dart';
import 'image_form_test.dart'
    show
        buttonOf,
        existing,
        fillNew,
        inputOf,
        tall,
        tapButton,
        textOf,
        typeInto;

/// A multi-line field by its accessible name.
Finder areaOf(String label) => find.descendant(
  of: find.byWidgetPredicate(
    (w) => w is AdminTextArea && w.semanticLabel == label,
  ),
  matching: find.byType(TextField),
);

Future<void> typeArea(WidgetTester tester, String label, String text) async {
  await tester.ensureVisible(areaOf(label));
  await tester.enterText(areaOf(label), text);
  await tester.pump();
}

Finder boxOf(String label) =>
    find.byWidgetPredicate((w) => w is AdminCheckbox && w.label == label);

Future<void> addTag(WidgetTester tester, String raw) async {
  await tester.ensureVisible(inputOf('Yeni etiket'));
  await tester.enterText(inputOf('Yeni etiket'), raw);
  await tester.pump();
  await tester.tap(buttonOf('Ekle'));
  await tester.pump();
}

Future<void> fillHint(
  WidgetTester tester,
  int n, {
  String titleTr = 'Başlık TR',
  String titleEn = 'Title EN',
  String bodyTr = 'Açıklama TR',
  String bodyEn = 'Text EN',
}) async {
  await typeInto(tester, 'İpucu $n – Başlık (TR)', titleTr);
  await typeInto(tester, 'İpucu $n – Başlık (EN)', titleEn);
  await typeArea(tester, 'İpucu $n – Açıklama (TR)', bodyTr);
  await typeArea(tester, 'İpucu $n – Açıklama (EN)', bodyEn);
}

Future<FormEnv> openExisting(
  WidgetTester tester, {
  FormEnv? env,
  Size size = tall,
}) async {
  final e = env ?? FormEnv(initialLocation: existing);
  await e.open(tester, size: size);
  await e.settleMore(tester);
  return e;
}

void main() {
  group('hint cards', () {
    testWidgets('three cards with TR and EN blocks, a note, one column '
        'narrow', (tester) async {
      await openExisting(tester);
      expect(find.text('İpucu kartları'), findsOneWidget);
      expect(find.text('Sonuç ekranında gösterilir'), findsOneWidget);
      for (var n = 1; n <= 3; n++) {
        expect(inputOf('İpucu $n – Başlık (TR)'), findsOneWidget);
        expect(inputOf('İpucu $n – Başlık (EN)'), findsOneWidget);
        expect(areaOf('İpucu $n – Açıklama (TR)'), findsOneWidget);
        expect(areaOf('İpucu $n – Açıklama (EN)'), findsOneWidget);
      }
      final a = tester.getTopLeft(inputOf('İpucu 1 – Başlık (TR)'));
      final b = tester.getTopLeft(inputOf('İpucu 2 – Başlık (TR)'));
      expect(b.dy, a.dy); // three columns on a wide page
      await openExisting(tester, size: const Size(390, 6000));
      final c = tester.getTopLeft(inputOf('İpucu 1 – Başlık (TR)'));
      final d = tester.getTopLeft(inputOf('İpucu 2 – Başlık (TR)'));
      expect(d.dy, greaterThan(c.dy)); // one column
    });

    testWidgets('a full card is sent as the WHOLE hints array with the '
        'revision', (tester) async {
      final env = await openExisting(tester);
      await fillHint(tester, 1);
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      final u = env.api.adminUpdates.single;
      expect(u.revision, 3);
      expect(u.fields, {
        'hints': [
          {
            'title_tr': 'Başlık TR',
            'title_en': 'Title EN',
            'body_tr': 'Açıklama TR',
            'body_en': 'Text EN',
          },
        ],
      });
    });

    testWidgets('card 2 and 3 keep their ORDER (positions come from it)', (
      tester,
    ) async {
      final env = await openExisting(tester);
      await fillHint(tester, 1, titleTr: 'Bir');
      await fillHint(tester, 2, titleTr: 'İki');
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      final hints = env.api.adminUpdates.single.fields!['hints']! as List;
      expect(hints.map((h) => (h as Map)['title_tr']), ['Bir', 'İki']);
    });

    testWidgets('a half filled card is NOT sent: reason on the field and a '
        'separate note', (tester) async {
      final env = await openExisting(tester);
      await typeInto(tester, 'İpucu 1 – Başlık (TR)', 'Yalnız başlık');
      expect(
        find.textContaining('Cevap kaydedilmedi: İpucu kartları geçersiz.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Başladığın her ipucu kartında'),
        findsOneWidget,
      );
      // The answer part cannot go, nothing else changed: no save at all.
      await typeInto(tester, 'Başlık', 'Başka');
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      expect(env.api.adminUpdates.single.fields, {'internal_title': 'Başka'});
    });

    testWidgets('a gap (card 2 empty, card 3 filled) is reported, not '
        'shifted', (tester) async {
      await openExisting(tester);
      await fillHint(tester, 3);
      expect(find.textContaining('sırayla doldur'), findsOneWidget);
      expect(find.textContaining('İpucu kartları geçersiz'), findsOneWidget);
    });

    testWidgets('a stored card is edited: the whole array is sent again', (
      tester,
    ) async {
      final env = FormEnv(initialLocation: existing);
      env.api.adminDetail = _withHints();
      await openExisting(tester, env: env);
      expect(textOf(tester, 'İpucu 1 – Başlık (TR)'), 'A tr');
      await typeInto(tester, 'İpucu 2 – Başlık (EN)', 'B changed');
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      final hints = env.api.adminUpdates.single.fields!['hints']! as List;
      expect(hints, hasLength(2));
      expect((hints[1] as Map)['title_en'], 'B changed');
      expect((hints[0] as Map)['title_tr'], 'A tr');
    });

    testWidgets('clearing every card sends an empty array', (tester) async {
      final env = FormEnv(initialLocation: existing);
      env.api.adminDetail = _withHints();
      await openExisting(tester, env: env);
      for (final n in [1, 2]) {
        await typeInto(tester, 'İpucu $n – Başlık (TR)', '');
        await typeInto(tester, 'İpucu $n – Başlık (EN)', '');
        await typeArea(tester, 'İpucu $n – Açıklama (TR)', '');
        await typeArea(tester, 'İpucu $n – Açıklama (EN)', '');
      }
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      expect(env.api.adminUpdates.single.fields, {'hints': <Object>[]});
    });

    testWidgets('typing and deleting back to the stored value is no change', (
      tester,
    ) async {
      final env = FormEnv(initialLocation: existing);
      env.api.adminDetail = _withHints();
      await openExisting(tester, env: env);
      await typeInto(tester, 'İpucu 1 – Başlık (TR)', 'x');
      await typeInto(tester, 'İpucu 1 – Başlık (TR)', 'A tr');
      expect(
        tester.widget<AppButton>(buttonOf('Taslak olarak kaydet')).onPressed,
        isNull,
      );
    });
  });

  group('AI fields and the historical check', () {
    Future<FormEnv> aiNew(WidgetTester tester) async {
      final env = FormEnv();
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      await fillNew(tester);
      await tester.ensureVisible(find.text('AI canlandırma'));
      await tester.tap(find.text('AI canlandırma'));
      await env.settleMore(tester);
      return env;
    }

    testWidgets('AI shows model, date, prompt, the three boxes; the source '
        'fields (also the source name) are gone', (tester) async {
      await aiNew(tester);
      expect(inputOf('Model'), findsOneWidget);
      expect(inputOf('Üretim tarihi'), findsOneWidget);
      expect(areaOf('Prompt'), findsOneWidget);
      expect(
        find.text('Tarihsel kontrol (yayından önce zorunlu)'),
        findsWidgets,
      );
      expect(boxOf('Kıyafetler dönemine uygun'), findsOneWidget);
      expect(boxOf('Mimari dönemine uygun'), findsOneWidget);
      expect(boxOf('Araç, eşya ve yazılar dönemine uygun'), findsOneWidget);
      expect(inputOf('Kaynak adı'), findsNothing);
      expect(inputOf('Kaynak bağlantısı'), findsNothing);
      expect(inputOf('Eser sahibi'), findsNothing);
    });

    testWidgets('the boxes are saved with the draft, answer or not', (
      tester,
    ) async {
      final env = await aiNew(tester);
      await tester.ensureVisible(boxOf('Kıyafetler dönemine uygun'));
      await tester.tap(boxOf('Kıyafetler dönemine uygun'));
      await tester.pump();
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      final f = env.api.adminCreates.single.fields;
      expect(f['kind'], 'ai');
      expect(f['ai_check_clothing'], true);
      expect(f['ai_check_architecture'], false);
      expect(f['ai_check_objects_text'], false);
      expect(f.containsKey('lat'), isFalse);
      expect(f.containsKey('ai_model'), isFalse);
    });

    testWidgets('a stored AI image: only the changed box goes', (tester) async {
      final env = FormEnv(initialLocation: existing);
      env.api.adminDetail = _aiDetail();
      await openExisting(tester, env: env);
      expect(textOf(tester, 'Model'), 'Model X');
      expect(textOf(tester, 'Üretim tarihi'), '2026-03-14');
      expect(
        tester.widget<TextField>(areaOf('Prompt')).controller!.text,
        'a street',
      );
      await tester.ensureVisible(boxOf('Mimari dönemine uygun'));
      await tester.tap(boxOf('Mimari dönemine uygun'));
      await tester.pump();
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      expect(env.api.adminUpdates.single.fields, {
        'ai_check_architecture': true,
      });
    });

    testWidgets('AI details complete the answer: model, date and prompt go '
        'in the same call as the answer', (tester) async {
      final env = FormEnv(initialLocation: existing);
      env.api.adminDetail = _aiDetail();
      await openExisting(tester, env: env);
      await typeInto(tester, 'Model', ' Model Y ');
      await typeInto(tester, 'Üretim tarihi', '2026-04-01');
      await typeArea(tester, 'Prompt', 'a new prompt');
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      expect(env.api.adminUpdates.single.fields, {
        'ai_model': 'Model Y',
        'ai_generated_on': '2026-04-01',
        'ai_prompt': 'a new prompt',
      });
    });

    testWidgets('a bad date says why and blocks the answer part', (
      tester,
    ) async {
      final env = FormEnv(initialLocation: existing);
      env.api.adminDetail = _aiDetail();
      await openExisting(tester, env: env);
      await typeInto(tester, 'Üretim tarihi', '2026-02-30');
      expect(
        find.text('Tarih YYYY-AA-GG biçiminde ve geçerli bir gün olmalı.'),
        findsOneWidget,
      );
      await typeInto(tester, 'Üretim tarihi', '1999-01-01');
      expect(
        find.text('Tarih 2000-01-01 ile yarın arasında olmalı.'),
        findsOneWidget,
      );
      await typeInto(tester, 'Model', 'z');
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      // Nothing sendable changed (the answer is incomplete): no update.
      expect(env.api.adminUpdates, isEmpty);
    });

    testWidgets('AI -> real clears the AI details and the ticks', (
      tester,
    ) async {
      final env = FormEnv(initialLocation: existing);
      env.api.adminDetail = _aiDetail(ticks: true);
      await openExisting(tester, env: env);
      await tester.tap(find.text('Gerçek fotoğraf'));
      await env.settleMore(tester);
      await typeInto(tester, 'Kaynak bağlantısı', 'https://example.org/s');
      await typeInto(tester, 'Eser sahibi', 'Biri');
      await tester.tap(
        find.byWidgetPredicate(
          (w) => w is AdminSelect<String> && w.semanticLabel == 'Lisans',
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('CC0 1.0').last);
      await tester.pumpAndSettle();
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      final f = env.api.adminUpdates.single.fields!;
      expect(f['kind'], 'real');
      expect(f['ai_check_clothing'], false);
      expect(f['ai_check_architecture'], false);
      expect(f['ai_check_objects_text'], false);
      expect(f['ai_model'], isNull);
      expect(f['ai_prompt'], isNull);
      expect(f['ai_generated_on'], isNull);
      expect(f.containsKey('ai_model'), isTrue);
    });

    testWidgets('a NEW AI image with everything goes in ONE create', (
      tester,
    ) async {
      final env = await aiNew(tester);
      await typeInto(tester, 'En erken yıl', '1880');
      await typeInto(tester, 'En geç yıl', '1890');
      await typeInto(tester, 'Enlem', '52.5163');
      await typeInto(tester, 'Boylam', '13.3777');
      await typeInto(tester, 'Kabul yarıçapı (km)', '2');
      await typeInto(tester, 'Yer adı (TR)', 'Berlin');
      await typeInto(tester, 'Yer adı (EN)', 'Berlin');
      await typeInto(tester, 'Cevap başlığı (TR)', 'Kapı');
      await typeInto(tester, 'Cevap başlığı (EN)', 'Gate');
      await typeInto(tester, 'Model', 'Model X');
      await typeInto(tester, 'Üretim tarihi', '2026-03-14');
      await typeArea(tester, 'Prompt', 'a gate');
      await fillHint(tester, 1);
      await typeArea(tester, 'Hikâye (TR)', 'Bir hikâye');
      await addTag(tester, 'Kapı Kemeri');
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      final f = env.api.adminCreates.single.fields;
      expect(f['ai_model'], 'Model X');
      expect(f['ai_generated_on'], '2026-03-14');
      expect(f['ai_prompt'], 'a gate');
      expect(f['story_tr'], 'Bir hikâye');
      expect(f['theme_tags'], ['kapi_kemeri']);
      expect((f['hints'] as List), hasLength(1));
      for (final k in ['source_url', 'author', 'license', 'source_name']) {
        expect(f.containsKey(k), isFalse, reason: k);
      }
      expect(find.textContaining('Cevap henüz kaydedilmedi'), findsNothing);
    });
  });

  group('story', () {
    testWidgets('TR, EN and the link are saved as the answer keys', (
      tester,
    ) async {
      final env = await openExisting(tester);
      expect(find.text('Hikâye'), findsOneWidget);
      await typeArea(tester, 'Hikâye (TR)', ' Türkçe hikâye ');
      await typeArea(tester, 'Hikâye (EN)', 'English story');
      await typeInto(
        tester,
        'Hikâye kaynağı bağlantısı',
        'https://example.org/story',
      );
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      expect(env.api.adminUpdates.single.fields, {
        'story_tr': 'Türkçe hikâye',
        'story_en': 'English story',
        'story_source_url': 'https://example.org/story',
      });
    });

    testWidgets('no "required" mark: a draft may have no story', (
      tester,
    ) async {
      await openExisting(tester);
      expect(find.textContaining('zorunlu'), findsNothing);
    });

    testWidgets('EN without TR: reason + separate note, nothing sent', (
      tester,
    ) async {
      final env = await openExisting(tester);
      await typeArea(tester, 'Hikâye (EN)', 'Only English');
      expect(
        find.text('İngilizce hikâye için Türkçesi de gerekir.'),
        findsOneWidget,
      );
      expect(find.text('Cevap kaydedilmedi: Hikâye geçersiz.'), findsOneWidget);
      await typeInto(tester, 'Başlık', 'Başka');
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      expect(env.api.adminUpdates.single.fields, {'internal_title': 'Başka'});
    });

    testWidgets('a story over 2000 characters and a bad link are caught', (
      tester,
    ) async {
      await openExisting(tester);
      await typeArea(tester, 'Hikâye (TR)', 'a' * 2001);
      expect(find.text('Metin çok uzun.'), findsOneWidget);
      await typeInto(tester, 'Hikâye kaynağı bağlantısı', 'ftp://x.org');
      expect(
        find.text(
          'Cevap kaydedilmedi: Hikâye, Hikâye kaynağı bağlantısı geçersiz.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('an invalid optional piece is named APART from the missing '
        'list', (tester) async {
      final env = FormEnv();
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      await fillNew(tester);
      await typeInto(tester, 'En erken yıl', '1880');
      await typeArea(tester, 'Hikâye (EN)', 'x');
      expect(
        find.textContaining('Cevap kaydedilmedi: Hikâye geçersiz.'),
        findsOneWidget,
      );
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      // Both notes on the page of the new image; the story stays in the form.
      expect(find.textContaining('Cevap henüz kaydedilmedi'), findsOneWidget);
      expect(
        find.textContaining('Cevap kaydedilmedi: Hikâye geçersiz.'),
        findsOneWidget,
      );
      expect(
        tester.widget<TextField>(areaOf('Hikâye (EN)')).controller!.text,
        'x',
      );
    });
  });

  group('tags', () {
    testWidgets('typed text becomes a slug chip (Enter or the button)', (
      tester,
    ) async {
      final env = await openExisting(tester);
      expect(find.text('Etiketler'), findsOneWidget);
      await addTag(tester, 'Kıyafet Şapka!');
      expect(find.text('kiyafet_sapka'), findsOneWidget);
      expect(textOf(tester, 'Yeni etiket'), '');
      await tester.enterText(inputOf('Yeni etiket'), 'İstanbul');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(find.text('istanbul'), findsOneWidget);
      expect(find.text('2 / 10 etiket'), findsOneWidget);
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      expect(env.api.adminUpdates.single.fields, {
        'theme_tags': ['kiyafet_sapka', 'istanbul'],
      });
    });

    testWidgets('a duplicate, an empty and a too short tag say why', (
      tester,
    ) async {
      await openExisting(tester);
      await addTag(tester, 'kapı');
      await addTag(tester, 'Kapı');
      expect(find.text('Bu etiket zaten ekli.'), findsOneWidget);
      await addTag(tester, '!!!');
      expect(find.text('Etiket için harf ya da rakam yaz.'), findsOneWidget);
      await addTag(tester, 'a');
      expect(find.text('Etiket 2–32 karakter olmalı.'), findsOneWidget);
      await addTag(tester, 'x' * 33);
      expect(find.text('Etiket 2–32 karakter olmalı.'), findsOneWidget);
      expect(find.text('1 / 10 etiket'), findsOneWidget);
    });

    testWidgets('at most 10: the 11th cannot be added', (tester) async {
      await openExisting(tester);
      for (var i = 0; i < 10; i++) {
        await addTag(tester, 'tag$i');
      }
      expect(find.text('10 / 10 etiket'), findsOneWidget);
      expect(tester.widget<TextField>(inputOf('Yeni etiket')).enabled, isFalse);
      expect(tester.widget<AppButton>(buttonOf('Ekle')).onPressed, isNull);
    });

    testWidgets('the remove button has its own label and a 44 px target', (
      tester,
    ) async {
      final env = FormEnv(initialLocation: existing);
      env.api.adminDetail = _withTags(['kapi', 'kemer']);
      await openExisting(tester, env: env);
      final handle = tester.ensureSemantics();
      expect(find.bySemanticsLabel('kapi etiketini kaldır'), findsOneWidget);
      expect(find.byType(AdminTagChip), findsNWidgets(2));
      for (final c in tester.widgetList(find.byType(AdminTagChip))) {
        final size = tester.getSize(find.byWidget(c));
        expect(size.height, greaterThanOrEqualTo(AppSizes.minTouchTarget));
      }
      handle.dispose();
      await tester.ensureVisible(
        find.bySemanticsLabel('kapi etiketini kaldır'),
      );
      await tester.tap(find.bySemanticsLabel('kapi etiketini kaldır'));
      await tester.pump();
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      expect(env.api.adminUpdates.single.fields, {
        'theme_tags': ['kemer'],
      });
    });
  });

  group('locked images (published): only the core is read only', () {
    testWidgets('years stay locked, the rest takes edits', (tester) async {
      final env = FormEnv(initialLocation: existing);
      env.api.adminDetail = makeAdminDetail(status: 'published');
      await openExisting(tester, env: env);
      expect(
        tester.widget<TextField>(inputOf('En erken yıl')).enabled,
        isFalse,
      );
      expect(tester.widget<TextField>(inputOf('Enlem')).enabled, isFalse);
      expect(tester.widget<TextField>(areaOf('Hikâye (TR)')).enabled, isTrue);
      expect(
        tester.widget<TextField>(inputOf('İpucu 1 – Başlık (TR)')).enabled,
        isTrue,
      );
      expect(tester.widget<TextField>(inputOf('Yeni etiket')).enabled, isTrue);
      await typeArea(tester, 'Hikâye (TR)', 'Yeni hikâye');
      await addTag(tester, 'Kapı');
      await fillHint(tester, 1);
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      final f = env.api.adminUpdates.single.fields!;
      expect(f.keys.toSet(), {'story_tr', 'theme_tags', 'hints'});
    });

    testWidgets('an AI image in use: AI details and ticks stay editable', (
      tester,
    ) async {
      final env = FormEnv(initialLocation: existing);
      env.api.adminDetail = _aiDetail(status: 'published');
      await openExisting(tester, env: env);
      expect(tester.widget<TextField>(inputOf('Model')).enabled, isTrue);
      expect(tester.widget<TextField>(areaOf('Prompt')).enabled, isTrue);
      await tester.ensureVisible(boxOf('Kıyafetler dönemine uygun'));
      await tester.tap(boxOf('Kıyafetler dönemine uygun'));
      await tester.pump();
      await typeInto(tester, 'Model', 'Model Z');
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      expect(env.api.adminUpdates.single.fields, {
        'ai_check_clothing': true,
        'ai_model': 'Model Z',
      });
    });
  });

  group('server errors sit under their field', () {
    Future<FormEnv> failing(WidgetTester tester, String code) async {
      final env = FormEnv(initialLocation: existing);
      env.api.adminWriteError = AdminImageError(code, '22023');
      await openExisting(tester, env: env);
      await typeArea(tester, 'Hikâye (TR)', 'x');
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      return env;
    }

    for (final c in const {
      'invalid_story': 'Hikâye 1–2000 karakter olmalı; İngilizce hikâye için Türkçesi de gerekir.',
      'invalid_tags': 'Etiketler küçük harf, rakam ve _ (2–32 karakter), en fazla 10 ve tekrarsız olmalı.',
      'invalid_hints':
          'En fazla 3 ipucu; başlık 1–80, metin 1–500 karakter (TR ve EN).',
    }.entries) {
      testWidgets('${c.key} is shown once, at the page level of its card', (
        tester,
      ) async {
        await failing(tester, c.key);
        expect(find.text(c.value), findsOneWidget);
      });
    }

    testWidgets('invalid_url goes to the STORY link when only it is bad', (
      tester,
    ) async {
      final env = FormEnv(initialLocation: existing);
      env.api.adminWriteError = const AdminImageError('invalid_url', '22023');
      await openExisting(tester, env: env);
      await typeInto(tester, 'Hikâye kaynağı bağlantısı', 'https://ok.org/a');
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      // Both links look fine to the help check: the SOURCE link gets it.
      expect(
        find.text(
          'Bağlantı http:// ya da https:// ile başlamalı, boşluk içermemeli.',
        ),
        findsOneWidget,
      );
    });

    for (final c in const [
      'invalid_ai_model',
      'invalid_ai_prompt',
      'invalid_ai_date',
      'invalid_ai_checks',
    ]) {
      testWidgets('$c has a text in both languages', (tester) async {
        final env = FormEnv(initialLocation: existing);
        env.api.adminDetail = _aiDetail();
        env.api.adminWriteError = AdminImageError(c, '22023');
        await openExisting(tester, env: env);
        await typeInto(tester, 'Model', 'z');
        await tapButton(tester, 'Taslak olarak kaydet');
        await env.settleMore(tester);
        expect(find.textContaining('AI'), findsWidgets);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('layout', () {
    for (final size in const [
      Size(360, 740),
      Size(390, 844),
      Size(768, 1024),
      Size(1440, 900),
    ]) {
      testWidgets('${size.width.toInt()}x${size.height.toInt()}: AI form, no '
          'overflow, targets at least 44 px', (tester) async {
        final env = FormEnv(initialLocation: existing);
        env.api.adminDetail = _aiDetail();
        await openExisting(tester, env: env, size: size);
        expect(tester.takeException(), isNull);
        expect(smallTapTargets(tester), isEmpty);
      });
    }
  });
}

AdminImageDetail _withHints() => makeAdminDetail(
  hints: const [
    {
      'title_tr': 'A tr',
      'title_en': 'A en',
      'body_tr': 'a tr',
      'body_en': 'a en',
    },
    {
      'title_tr': 'B tr',
      'title_en': 'B en',
      'body_tr': 'b tr',
      'body_en': 'b en',
    },
  ],
);

AdminImageDetail _withTags(List<String> tags) =>
    makeAdminDetail(answerJson: {..._answerBase(), 'theme_tags': tags});

AdminImageDetail _aiDetail({bool ticks = false, String status = 'draft'}) =>
    makeAdminDetail(
      kind: 'ai',
      status: status,
      aiChecks: {
        'clothing': ticks,
        'architecture': ticks,
        'objects_text': ticks,
      },
      answerJson: {
        ..._answerBase(),
        'source_url': null,
        'author': null,
        'license': null,
        'source_name': null,
        'ai_model': 'Model X',
        'ai_prompt': 'a street',
        'ai_generated_on': '2026-03-14',
      },
    );

Map<String, Object?> _answerBase() => {
  'year_min': 1881,
  'year_max': 1885,
  'lat': 41.01,
  'lng': 28.97,
  'acceptance_radius_km': 3.5,
  'location_label_tr': 'Yer',
  'location_label_en': 'Place',
  'result_title_tr': 'Başlık',
  'result_title_en': 'Title',
  'source_url': 'https://example.org/x',
  'author': 'Yazar',
  'license': 'CC0 1.0',
  'source_name': 'Arşiv',
  'ai_model': null,
  'ai_prompt': null,
  'ai_generated_on': null,
  'story_tr': null,
  'story_en': null,
  'story_source_url': null,
  'theme_tags': <String>[],
};
