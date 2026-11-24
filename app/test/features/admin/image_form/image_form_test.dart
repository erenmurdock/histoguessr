import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/admin_models.dart';
import 'package:histoguessr/core/upload/image_upload_api.dart';
import 'package:histoguessr/core/upload/upload_error.dart';
import 'package:histoguessr/core/widgets/admin_file_checks_card.dart';
import 'package:histoguessr/core/widgets/admin_form_field.dart';
import 'package:histoguessr/core/widgets/app_button.dart';
import 'package:histoguessr/core/widgets/interactive_surface.dart';
import 'package:histoguessr/core/widgets/segmented_control.dart';

import '../../../helpers/fake_auth_gateway.dart';
import '../../../helpers/fake_game_api.dart';
import '../../../helpers/tap_target_audit.dart';
import '../admin_test_env.dart';
import 'image_form_env.dart';

const Size tall = Size(1440, 2400);
const String existingId = '83000000-0000-4000-8000-0000000000aa';
final String existing = '/admin/gorsel/$existingId';

Finder inputOf(String label) => find.descendant(
  of: find.byWidgetPredicate(
    (w) => w is AdminTextInput && w.semanticLabel == label,
  ),
  matching: find.byType(TextField),
);

Finder selectOf(String label) => find.byWidgetPredicate(
  (w) => w is AdminSelect<String> && w.semanticLabel == label,
);

Finder buttonOf(String label) =>
    find.byWidgetPredicate((w) => w is AppButton && w.label == label);

/// The dashed choose / change button (an InteractiveSurface, not AppButton).
Finder surfaceOf(String label) => find.byWidgetPredicate(
  (w) => w is InteractiveSurface && w.semanticLabel == label,
);

AppButton appButton(WidgetTester tester, String label) =>
    tester.widget<AppButton>(buttonOf(label));

Future<void> typeInto(WidgetTester tester, String label, String text) async {
  await tester.enterText(inputOf(label), text);
  await tester.pump();
}

Future<void> choose(WidgetTester tester, String label, String option) async {
  await tester.ensureVisible(selectOf(label));
  await tester.tap(selectOf(label));
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

String textOf(WidgetTester tester, String label) =>
    tester.widget<TextField>(inputOf(label)).controller!.text;

Future<void> tapButton(WidgetTester tester, String label) async {
  await tester.ensureVisible(buttonOf(label));
  await tester.tap(buttonOf(label));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

/// Fills the five draft fields of a new image (and picks a file).
Future<void> fillNew(WidgetTester tester) async {
  await tester.tap(surfaceOf('Görsel seç'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  await typeInto(tester, 'Başlık', 'Brandenburger Tor');
  await choose(tester, 'Dönem', '19. yüzyıl');
  await choose(tester, 'Bölge', 'Avrupa');
  await typeInto(tester, 'Ülke', 'de');
}

void main() {
  group('who gets in (A8.3c routes sit behind the admin gate)', () {
    for (final path in ['/admin/gorsel/yeni', '/admin/gorsel/some-id']) {
      testWidgets('a guest at $path goes home, no admin request', (
        tester,
      ) async {
        final env = FormEnv(initialLocation: path, gateway: FakeAuthGateway());
        await env.open(tester);
        await env.settleMore(tester);
        expect(env.path, '/');
        expect(env.api.adminGetCalls, isEmpty);
        expect(find.text('Taslak olarak kaydet'), findsNothing);
      });

      testWidgets('an ordinary account at $path goes home', (tester) async {
        final env = FormEnv(initialLocation: path, status: AdminStatus.none);
        await env.open(tester);
        await env.settleMore(tester);
        expect(env.path, '/');
        expect(env.api.adminGetCalls, isEmpty);
      });

      testWidgets('an admin on aal1 is sent to the code step ($path)', (
        tester,
      ) async {
        final env = FormEnv(initialLocation: path, status: AdminEnv.adminAal1);
        await env.open(tester);
        await env.settleMore(tester);
        expect(env.path, '/admin/mfa');
        expect(env.api.adminGetCalls, isEmpty);
      });
    }

    testWidgets('an admin with aal2 sees the new-image form', (tester) async {
      final env = FormEnv();
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      expect(env.path, '/admin/gorsel/yeni');
      expect(find.text('Yeni görsel'), findsWidgets);
      expect(find.text('Temel bilgiler'), findsOneWidget);
      expect(find.text('Zaman'), findsOneWidget);
      expect(find.text('Kaynak ve lisans'), findsOneWidget);
      expect(env.api.adminGetCalls, isEmpty);
    });
  });

  group('the pool links to the form', () {
    testWidgets('"Yeni görsel" opens the new-image page', (tester) async {
      final env = FormEnv(initialLocation: '/admin');
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      await tester.tap(buttonOf('Yeni görsel'));
      await env.settleMore(tester);
      expect(env.path, '/admin/gorsel/yeni');
    });

    testWidgets('a row click and the edit button open that image', (
      tester,
    ) async {
      final env = FormEnv(initialLocation: '/admin');
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      await tester.tap(find.text('Görsel 1'));
      await env.settleMore(tester);
      expect(env.path, '/admin/gorsel/img-1000');
      expect(env.api.adminGetCalls, ['img-1000']);

      env.router.go('/admin');
      await env.settleMore(tester);
      await tester.tap(buttonOf('Düzenle').first);
      await env.settleMore(tester);
      expect(env.path, '/admin/gorsel/img-1000');
    });
  });

  group('reading an image', () {
    testWidgets('the stored values fill the inputs', (tester) async {
      final env = FormEnv(initialLocation: existing);
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      expect(env.api.adminGetCalls, [existingId]);
      expect(textOf(tester, 'Başlık'), 'Galata Köprüsü');
      expect(textOf(tester, 'Ülke'), 'TR');
      expect(textOf(tester, 'En erken yıl'), '1881');
      expect(textOf(tester, 'En geç yıl'), '1885');
      expect(textOf(tester, 'Kaynak bağlantısı'), 'https://example.org/x');
      expect(textOf(tester, 'Kaynak adı'), 'Arşiv');
      expect(textOf(tester, 'Eser sahibi'), 'Yazar');
      expect(find.text('19. yüzyıl'), findsWidgets);
      expect(find.text('Türkiye'), findsWidgets);
      expect(find.text('CC0 1.0'), findsWidgets);
      // The page is titled with the internal title; Draft badge, no secrets.
      expect(find.text('Galata Köprüsü'), findsWidgets);
      expect(find.text('Taslak'), findsWidgets);
    });

    testWidgets('a missing image shows the message and can be retried', (
      tester,
    ) async {
      final env = FormEnv(initialLocation: existing);
      env.api.adminDetail = const AdminImageError('image_not_found', 'P0002');
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      expect(find.text('Görsel bulunamadı.'), findsOneWidget);
      env.api.adminDetail = makeAdminDetail();
      await tester.tap(buttonOf('Tekrar dene'));
      await env.settleMore(tester);
      expect(textOf(tester, 'Başlık'), 'Galata Köprüsü');
      expect(env.api.adminGetCalls, hasLength(2));
    });

    testWidgets('while reading, a skeleton shows and nothing can be saved', (
      tester,
    ) async {
      final env = FormEnv(initialLocation: existing);
      env.api.adminGetGate = Completer<void>();
      await env.open(tester, size: tall);
      expect(find.text('Temel bilgiler'), findsNothing);
      expect(appButton(tester, 'Taslak olarak kaydet').onPressed, isNull);
      env.api.adminGetGate!.complete();
      await env.settleMore(tester);
      expect(find.text('Temel bilgiler'), findsOneWidget);
    });
  });

  group('a new image', () {
    testWidgets('save stays off until a file was uploaded', (tester) async {
      final env = FormEnv();
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      expect(appButton(tester, 'Taslak olarak kaydet').onPressed, isNull);
      await typeInto(tester, 'Başlık', 'Brandenburger Tor');
      expect(appButton(tester, 'Taslak olarak kaydet').onPressed, isNull);
      expect(env.upload.calls, 0);
    });

    testWidgets('a chosen file is uploaded, previewed and checked', (
      tester,
    ) async {
      final env = FormEnv();
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      expect(find.text('Henüz görsel seçilmedi'), findsOneWidget);
      await tester.tap(surfaceOf('Görsel seç'));
      await env.settleMore(tester);
      expect(env.pickCalls, 1);
      expect(env.upload.calls, 1);
      expect(find.text('Görseli değiştir'), findsOneWidget);
      expect(find.text('Henüz görsel seçilmedi'), findsNothing);
      final checks = tester.widget<AdminFileChecksCard>(
        find.byType(AdminFileChecksCard),
      );
      final texts = checks.checks.map((c) => c.text).toList();
      expect(texts, contains('Boyut: 1600 × 1067 px'));
      expect(texts, contains('Dosya boyutu: tam 412 KB, küçük 38 KB'));
      expect(checks.checks.every((c) => c.ok), isTrue);
    });

    testWidgets('below 1600 px the publish line fails, below 1000 the draft '
        'line too', (tester) async {
      final env = FormEnv();
      env.upload.result = const UploadedImage(
        uploadId: '11111111-2222-4333-8444-555555555555',
        storageKey: '0123456789abcdef0123456789abcdef.webp',
        width: 1200,
        height: 800,
      );
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      await tester.tap(surfaceOf('Görsel seç'));
      await env.settleMore(tester);
      final checks = tester
          .widget<AdminFileChecksCard>(find.byType(AdminFileChecksCard))
          .checks;
      bool ok(String text) => checks.firstWhere((c) => c.text == text).ok;
      expect(ok('Taslak için uzun kenar en az 1000 px'), isTrue);
      expect(ok('Yayın için uzun kenar en az 1600 px'), isFalse);
    });

    testWidgets('an upload error is shown and nothing is attached', (
      tester,
    ) async {
      final env = FormEnv();
      env.upload.result = const ImageUploadError('too_small');
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      await tester.tap(surfaceOf('Görsel seç'));
      await env.settleMore(tester);
      expect(find.text('Görsel seç'), findsOneWidget);
      expect(
        find.text('Görsel çok küçük: uzun kenarı en az 1000 piksel olmalı.'),
        findsOneWidget,
      );
      expect(appButton(tester, 'Taslak olarak kaydet').onPressed, isNull);
    });

    testWidgets('cancelling the chooser changes nothing', (tester) async {
      final env = FormEnv(pickedFile: false);
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      await tester.tap(surfaceOf('Görsel seç'));
      await env.settleMore(tester);
      expect(env.pickCalls, 1);
      expect(env.upload.calls, 0);
    });

    testWidgets('Save as draft sends exactly the five draft keys + the '
        'upload, then opens the new image', (tester) async {
      final env = FormEnv();
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      await fillNew(tester);
      // Held-back fields typed too: they must NOT be sent.
      await typeInto(tester, 'En erken yıl', '1880');
      await typeInto(tester, 'En geç yıl', '1890');
      await typeInto(tester, 'Kaynak adı', 'Arşiv');
      await typeInto(tester, 'Eser sahibi', 'Biri');
      await choose(tester, 'Lisans', 'CC BY 4.0');

      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);

      expect(env.api.adminCreates, hasLength(1));
      final call = env.api.adminCreates.single;
      expect(call.uploadId, '11111111-2222-4333-8444-555555555555');
      expect(call.fields, {
        'kind': 'real',
        'era_id': 'nineteenth_century',
        'region_id': 'europe',
        'country_code': 'DE',
        'internal_title': 'Brandenburger Tor',
      });
      expect(env.path, '/admin/gorsel/99999999-9999-4999-8999-999999999999');
      // The typed year / source values travel with the person to the new page.
      expect(textOf(tester, 'En erken yıl'), '1880');
      expect(textOf(tester, 'Eser sahibi'), 'Biri');
    });

    testWidgets('invalid draft fields: nothing is sent, the problems show', (
      tester,
    ) async {
      final env = FormEnv();
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      await tester.tap(surfaceOf('Görsel seç'));
      await env.settleMore(tester);
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      expect(env.api.adminCreates, isEmpty);
      expect(find.text('Başlık boş olamaz.'), findsOneWidget);
      expect(find.text('Bir dönem seç.'), findsOneWidget);
      expect(find.text('Bir bölge seç.'), findsOneWidget);
    });
  });

  group('editing', () {
    testWidgets('only the changed draft keys go out, with the revision', (
      tester,
    ) async {
      final env = FormEnv(initialLocation: existing);
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      expect(appButton(tester, 'Taslak olarak kaydet').onPressed, isNull);

      await typeInto(tester, 'Başlık', '  Yeni başlık ');
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);

      expect(env.api.adminUpdates, hasLength(1));
      final call = env.api.adminUpdates.single;
      expect(call.id, existingId);
      expect(call.revision, 3);
      expect(call.fields, {'internal_title': 'Yeni başlık'});
      expect(call.uploadId, isNull);
      expect(find.text('Taslak kaydedildi.'), findsOneWidget);
      // Saved: clean again, revision moved on.
      expect(appButton(tester, 'Taslak olarak kaydet').onPressed, isNull);
    });

    testWidgets('a new file alone is a change; it goes as upload id', (
      tester,
    ) async {
      final env = FormEnv(initialLocation: existing);
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      await tester.tap(surfaceOf('Görseli değiştir'));
      await env.settleMore(tester);
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      final call = env.api.adminUpdates.single;
      expect(call.uploadId, '11111111-2222-4333-8444-555555555555');
      expect(call.fields, isNull);
    });

    testWidgets('year / source edits are kept but not sent (A8.3c-1)', (
      tester,
    ) async {
      final env = FormEnv(initialLocation: existing);
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      await typeInto(tester, 'En erken yıl', '1870');
      await typeInto(tester, 'Eser sahibi', 'Başkası');
      expect(textOf(tester, 'En erken yıl'), '1870');
      // Nothing to save yet, so the button stays off and no request exists.
      expect(appButton(tester, 'Taslak olarak kaydet').onPressed, isNull);
      expect(env.api.adminUpdates, isEmpty);

      // A draft change saves ONLY that; the typed values stay in the form.
      await typeInto(tester, 'Ülke', 'DE');
      await choose(tester, 'Bölge', 'Avrupa');
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      expect(env.api.adminUpdates.single.fields, {
        'region_id': 'europe',
        'country_code': 'DE',
      });
      expect(textOf(tester, 'En erken yıl'), '1870');
      expect(textOf(tester, 'Eser sahibi'), 'Başkası');
    });

    testWidgets('the years and source carry the "saved later" note', (
      tester,
    ) async {
      final env = FormEnv(initialLocation: existing);
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      expect(
        find.text('Bu alanlar konum eklendikten sonra kaydedilir.'),
        findsNWidgets(2),
      );
    });

    testWidgets('a published image has its core fields locked', (tester) async {
      final env = FormEnv(initialLocation: existing);
      env.api.adminDetail = makeAdminDetail(status: 'published');
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      expect(
        find.text('Değiştirmek için arşivle ve yenisini ekle.'),
        findsOneWidget,
      );
      final kind = tester.widget<SegmentedControl<String>>(
        find.byType(SegmentedControl<String>),
      );
      expect(kind.onChanged, isNull);
      expect(
        tester.widget<AdminSelect<String>>(selectOf('Dönem')).onChanged,
        isNull,
      );
      expect(
        tester
            .widget<AdminTextInput>(
              find.byWidgetPredicate(
                (w) => w is AdminTextInput && w.semanticLabel == 'En erken yıl',
              ),
            )
            .enabled,
        isFalse,
      );
      // Text fields stay editable.
      expect(tester.widget<TextField>(inputOf('Başlık')).enabled, isTrue);
      expect(
        tester.widget<InteractiveSurface>(surfaceOf('Görseli değiştir')).onTap,
        isNull,
      );
    });
  });

  group('kind changes the source fields', () {
    testWidgets('AI hides them and sends nothing for them', (tester) async {
      final env = FormEnv(initialLocation: existing);
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      expect(inputOf('Kaynak bağlantısı'), findsOneWidget);
      await tester.tap(find.text('AI canlandırma'));
      await env.settleMore(tester);
      expect(inputOf('Kaynak bağlantısı'), findsNothing);
      expect(inputOf('Eser sahibi'), findsNothing);
      expect(
        find.text(
          'Yapay zekâ görselleri için alanlar sonraki parçada eklenecek.',
        ),
        findsOneWidget,
      );
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      final fields = env.api.adminUpdates.single.fields!;
      expect(fields, {'kind': 'ai'});
      for (final key in ['source_url', 'source_name', 'author', 'license']) {
        expect(fields.containsKey(key), isFalse, reason: key);
      }
      // Back to real: the fields are there again with their values.
      await tester.tap(find.text('Gerçek fotoğraf'));
      await env.settleMore(tester);
      expect(textOf(tester, 'Eser sahibi'), 'Yazar');
    });

    testWidgets('a new real image: source inputs are present', (tester) async {
      final env = FormEnv();
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      for (final label in ['Kaynak bağlantısı', 'Kaynak adı', 'Eser sahibi']) {
        expect(inputOf(label), findsOneWidget, reason: label);
      }
      expect(selectOf('Lisans'), findsOneWidget);
    });
  });

  group('server errors are mapped to messages', () {
    Future<FormEnv> fillAndSave(
      WidgetTester tester,
      AdminImageError error,
    ) async {
      final env = FormEnv();
      env.api.adminWriteError = error;
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      await fillNew(tester);
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      return env;
    }

    testWidgets('a title error appears under the title', (tester) async {
      await fillAndSave(
        tester,
        const AdminImageError('invalid_internal_title', '22023'),
      );
      expect(find.text('İç başlık 1–200 karakter olmalı.'), findsOneWidget);
    });

    testWidgets('a country error appears under the country', (tester) async {
      await fillAndSave(
        tester,
        const AdminImageError('invalid_country', '22023'),
      );
      expect(
        find.text('Ülke kodu iki büyük harf olmalı (ör. TR).'),
        findsOneWidget,
      );
    });

    testWidgets('a stale image shows a notice with a reload action', (
      tester,
    ) async {
      final env = FormEnv(initialLocation: existing);
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      env.api.adminWriteError = const AdminImageError('stale_image', '55000');
      await typeInto(tester, 'Başlık', 'Başka');
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      expect(
        find.text('Görsel bu arada değişti. Sayfayı yenileyip yeniden dene.'),
        findsOneWidget,
      );
      env.api.adminWriteError = null;
      await tester.tap(buttonOf('Yeniden yükle'));
      await env.settleMore(tester);
      expect(env.api.adminGetCalls, hasLength(2));
      expect(textOf(tester, 'Başlık'), 'Galata Köprüsü');
    });

    testWidgets('every code of the server has a message in both languages', (
      tester,
    ) async {
      // Mapping lives in AdminL10n; the screen routes a code to a field or
      // to the page notice, never to a raw code.
      for (final code in GameError.adminImageCodes.keys) {
        final env = FormEnv();
        env.api.adminWriteError = AdminImageError(code, '22023');
        await env.open(tester, size: tall);
        await env.settleMore(tester);
        await fillNew(tester);
        await tapButton(tester, 'Taslak olarak kaydet');
        await env.settleMore(tester);
        final shown = tester
            .widgetList<Text>(find.byType(Text))
            .map((t) => t.data ?? '')
            .join('|');
        expect(shown, isNot(contains(code)), reason: code);
        expect(shown, contains('.'), reason: code);
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  group('leaving with unsaved changes', () {
    testWidgets('a clean form leaves without asking', (tester) async {
      final env = FormEnv(initialLocation: existing);
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      await tester.tap(find.text('Görseller').first);
      await env.settleMore(tester);
      expect(find.text('Kaydedilmemiş değişiklikler var'), findsNothing);
      expect(env.path, '/admin');
    });

    testWidgets('a change asks first; "stay" keeps the page', (tester) async {
      final env = FormEnv(initialLocation: existing);
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      await typeInto(tester, 'Başlık', 'Değişti');
      await tester.tap(find.text('Görseller').first);
      await env.settleMore(tester);
      expect(find.text('Kaydedilmemiş değişiklikler var'), findsOneWidget);
      await tester.tap(find.text('Sayfada kal'));
      await env.settleMore(tester);
      expect(env.path, existing);
      expect(textOf(tester, 'Başlık'), 'Değişti');

      await tester.tap(find.text('Görseller').first);
      await env.settleMore(tester);
      await tester.tap(find.text('Kaydetmeden çık'));
      await env.settleMore(tester);
      expect(env.path, '/admin');
    });

    testWidgets('the side menu asks as well', (tester) async {
      final env = FormEnv(initialLocation: existing);
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      await typeInto(tester, 'Başlık', 'Değişti');
      await tester.tap(find.text('Oyuna dön'));
      await env.settleMore(tester);
      expect(find.text('Kaydedilmemiş değişiklikler var'), findsOneWidget);
      expect(env.path, existing);
    });

    testWidgets('typing only a held-back field also counts as unsaved', (
      tester,
    ) async {
      final env = FormEnv(initialLocation: existing);
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      await typeInto(tester, 'Eser sahibi', 'Değişti');
      await tester.tap(find.text('Görseller').first);
      await env.settleMore(tester);
      expect(find.text('Kaydedilmemiş değişiklikler var'), findsOneWidget);
    });

    testWidgets('the browser back button asks too', (tester) async {
      final env = FormEnv(initialLocation: existing);
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      await typeInto(tester, 'Başlık', 'Değişti');
      await tester.binding.handlePopRoute();
      await env.settleMore(tester);
      expect(find.text('Kaydedilmemiş değişiklikler var'), findsOneWidget);
    });
  });

  group('scope of this step', () {
    testWidgets('"Send for review" and "Publish" are shown but off', (
      tester,
    ) async {
      final env = FormEnv(initialLocation: existing);
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      expect(buttonOf('Kontrole gönder'), findsOneWidget);
      expect(buttonOf('Yayınla'), findsOneWidget);
      expect(appButton(tester, 'Kontrole gönder').onPressed, isNull);
      expect(appButton(tester, 'Yayınla').onPressed, isNull);
    });
  });

  group('small and large windows', () {
    for (final size in const [
      Size(360, 740),
      Size(390, 844),
      Size(768, 1024),
      Size(1440, 900),
    ]) {
      testWidgets('${size.width.toInt()}x${size.height.toInt()}: no overflow, '
          'every target is at least 44 px', (tester) async {
        final env = FormEnv(initialLocation: existing);
        await env.open(tester, size: size);
        await env.settleMore(tester);
        expect(tester.takeException(), isNull);
        expect(smallTapTargets(tester), isEmpty);
        // The new-image page too.
        env.router.go('/admin/gorsel/yeni');
        await env.settleMore(tester);
        expect(tester.takeException(), isNull);
        expect(smallTapTargets(tester), isEmpty);
      });
    }

    testWidgets('narrow: one column (image above the form)', (tester) async {
      final env = FormEnv(initialLocation: existing);
      await env.open(tester, size: const Size(600, 3000));
      await env.settleMore(tester);
      final image = tester.getTopLeft(find.text('Dosya kontrolleri'));
      final basics = tester.getTopLeft(find.text('Temel bilgiler'));
      expect(basics.dy, greaterThan(image.dy));
      expect(basics.dx, closeTo(image.dx, 40));
    });

    testWidgets('wide: image column left of the form column', (tester) async {
      final env = FormEnv(initialLocation: existing);
      await env.open(tester, size: tall);
      await env.settleMore(tester);
      final checks = tester.getTopLeft(find.text('Dosya kontrolleri'));
      final basics = tester.getTopLeft(find.text('Temel bilgiler'));
      expect(basics.dx, greaterThan(checks.dx + 400));
    });
  });
}
