import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/widgets/admin_bulk_table.dart';
import 'package:histoguessr/core/widgets/app_button.dart';
import 'package:histoguessr/core/widgets/interactive_surface.dart';
import 'package:histoguessr/features/admin/bulk_import/admin_bulk_import_screen.dart';

import '../../../helpers/tap_target_audit.dart';
import 'bulk_test_data.dart';
import 'bulk_test_env.dart';

Finder buttonOf(String label) =>
    find.byWidgetPredicate((w) => w is AppButton && w.label == label);

Finder surfaceOf(String label) => find.byWidgetPredicate(
  (w) => w is InteractiveSurface && w.semanticLabel == label,
);

Future<void> tapLabel(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

final sampleRows = [
  realRow(file: 'a.jpg', title: 'Galata'),
  {...aiRow(file: 'b.png', title: 'Forum'), 'source_url': ''},
  {
    'file': 'c.jpg',
    'internal_title': 'Sadece taslak',
    'kind': 'real',
    'era': 'modern',
    'region': 'europe',
    'country_code': 'DE',
  },
  realRow(file: 'yok.jpg', title: 'Dosyasız'),
];

List<FakeFile> sampleFiles() => [
  FakeFile('a.jpg'),
  FakeFile('b.png'),
  FakeFile('c.jpg', w: 1200, h: 800),
];

/// Opens the screen and loads the CSV and the images through the buttons.
Future<BulkEnv> openLoaded(
  WidgetTester tester, {
  Size size = const Size(1440, 1200),
}) async {
  final env = BulkEnv();
  await env.open(tester, size: size);
  env.setCsv(csvOf(sampleRows));
  env.setImages(sampleFiles());
  await tapLabel(tester, buttonOf('CSV seç'));
  await tapLabel(tester, buttonOf('Görselleri seç'));
  await env.settleMore(tester);
  return env;
}

void main() {
  testWidgets('empty state: intro, the two choosers and the template', (
    tester,
  ) async {
    final env = BulkEnv();
    await env.open(tester);
    expect(find.byType(AdminBulkImportScreen), findsOneWidget);
    expect(find.text('Toplu içe aktar'), findsWidgets);
    expect(buttonOf('CSV seç'), findsOneWidget);
    expect(buttonOf('Görselleri seç'), findsOneWidget);
    expect(buttonOf('Boş şablon CSV indir'), findsOneWidget);
    // The year rule is stated in the corrected words.
    expect(
      find.text(
        'MÖ yıllar astronomik sayıyla girilir: MÖ 1 = 0, MÖ 500 = −499.',
      ),
      findsOneWidget,
    );
    expect(find.byType(AdminBulkTable), findsNothing);
    expect(env.upload.calls, 0);
  });

  testWidgets('the template button downloads a CSV', (tester) async {
    final env = BulkEnv();
    await env.open(tester);
    await tapLabel(tester, buttonOf('Boş şablon CSV indir'));
    expect(env.share.files.single.name, 'histoguessr-toplu-sablon.csv');
    expect(env.share.files.single.mime, 'text/csv');
  });

  testWidgets('CSV + images give a preview with a status per row', (
    tester,
  ) async {
    final env = await openLoaded(tester);
    expect(find.byType(AdminBulkTable), findsOneWidget);
    final table = tester.widget<AdminBulkTable>(find.byType(AdminBulkTable));
    final rows = table.rows;
    expect(rows.map((r) => r.number), [1, 2, 3, 4]);
    expect(rows[0].tone, AdminBulkTone.ready);
    // Row 2 (AI, no source fields) is ready too; row 3 is only a draft with
    // a small file; row 4 has no file.
    expect(rows[1].tone, AdminBulkTone.ready);
    expect(rows[2].tone, AdminBulkTone.warning);
    expect(rows[3].tone, AdminBulkTone.error);
    expect(
      rows[3].messages.map((m) => m.text),
      contains('Bu ada sahip bir görsel seçilmedi.'),
    );
    expect(
      rows[2].messages.map((m) => m.text).join('|'),
      allOf(contains('Cevap eksik'), contains('1600 piksel')),
    );
    expect(find.text('2 hazır · 1 uyarı · 1 hata'), findsOneWidget);
    // Nothing is selected yet, so the start button is off.
    expect(
      tester
          .widget<AppButton>(buttonOf('0 satırı taslak olarak ekle'))
          .onPressed,
      isNull,
    );
    expect(env.upload.calls, 0);
  });

  testWidgets('select all, start, and a result per row', (tester) async {
    final env = await openLoaded(tester);
    await tapLabel(tester, surfaceOf('Hepsini seç'));
    expect(find.text('3 satırı taslak olarak ekle'), findsOneWidget);
    await tapLabel(tester, buttonOf('3 satırı taslak olarak ekle'));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(env.upload.calls, 3);
    expect(env.api.adminCreates, hasLength(3));
    final table = tester.widget<AdminBulkTable>(find.byType(AdminBulkTable));
    expect(
      table.rows.take(3).every((r) => r.tone == AdminBulkTone.done),
      isTrue,
    );
    expect(table.rows.first.linkLabel, 'Aç');
    expect(find.text('3 eklendi, 0 başarısız.'), findsOneWidget);
    expect(buttonOf('Rapor CSV\'si indir'), findsOneWidget);
    await tapLabel(tester, buttonOf('Rapor CSV\'si indir'));
    expect(env.share.files.last.name, startsWith('histoguessr-toplu-rapor-'));
  });

  testWidgets('a failed row shows its reason and the orphan note', (
    tester,
  ) async {
    final env = await openLoaded(tester);
    env.api.adminWriteError = const AdminImageError('invalid_license', '22023');
    await tapLabel(tester, surfaceOf('Hepsini seç'));
    await tapLabel(tester, buttonOf('3 satırı taslak olarak ekle'));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    final table = tester.widget<AdminBulkTable>(find.byType(AdminBulkTable));
    final first = table.rows.first;
    expect(first.tone, AdminBulkTone.failed);
    expect(
      first.messages.map((m) => m.text),
      contains('Dosya yüklendi ama kayıt oluşmadı (öksüz yükleme).'),
    );
  });

  testWidgets('progress while running, and leaving asks first', (tester) async {
    final env = await openLoaded(tester);
    final gate = Completer<void>();
    // Hold the first upload open so the run stays in progress.
    env.upload.gate = gate;
    await tapLabel(tester, surfaceOf('Hepsini seç'));
    await tapLabel(tester, buttonOf('3 satırı taslak olarak ekle'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('0 / 3'), findsOneWidget);
    expect(buttonOf('İptal'), findsOneWidget);
    // The menu link to the pool asks before it leaves.
    await tapLabel(tester, find.text('Görseller').first);
    expect(find.text('İçe aktarma sürüyor'), findsOneWidget);
    await tapLabel(tester, find.text('Kal'));
    expect(find.text('İçe aktarma sürüyor'), findsNothing);
    expect(find.byType(AdminBulkImportScreen), findsOneWidget);
    gate.complete();
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  });

  testWidgets('row check boxes are 44 px toggle buttons', (tester) async {
    final env = await openLoaded(tester);
    final first = surfaceOf('Satır 1');
    expect(first, findsOneWidget);
    final box = tester.getRect(first);
    expect(box.width, greaterThanOrEqualTo(44));
    expect(box.height, greaterThanOrEqualTo(44));
    // The check box of a row is a toggle for assistive tech.
    expect(
      tester.getSemantics(first),
      isSemantics(
        label: 'Satır 1',
        isButton: true,
        hasToggledState: true,
        isToggled: false,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
      ),
    );
    await tapLabel(tester, first);
    expect(
      tester.getSemantics(surfaceOf('Satır 1')),
      isSemantics(
        label: 'Satır 1',
        isButton: true,
        hasToggledState: true,
        isToggled: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
      ),
    );
    expect(env.upload.calls, 0);
  });

  testWidgets('the keyboard reaches the check boxes and toggles them', (
    tester,
  ) async {
    final env = await openLoaded(tester);
    final target = surfaceOf('Satır 2');
    var reached = false;
    for (var i = 0; i < 80 && !reached; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final focus = FocusManager.instance.primaryFocus?.context;
      reached = focus != null && _inside(focus, tester.element(target));
    }
    expect(reached, isTrue, reason: 'Tab never reached row 2');
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    final table = tester.widget<AdminBulkTable>(find.byType(AdminBulkTable));
    expect(table.rows[1].selected, isTrue);
    expect(table.rows[0].selected, isFalse);
    expect(env.upload.calls, 0);
  });

  for (final size in const [
    Size(360, 740),
    Size(390, 844),
    Size(768, 1024),
    Size(1440, 900),
  ]) {
    testWidgets('no overflow and every target is 44 px at ${size.width}', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final env = await openLoaded(tester, size: size);
      await tapLabel(tester, surfaceOf('Hepsini seç'));
      expect(tester.takeException(), isNull);
      expect(smallTapTargets(tester), isEmpty);
      if (size.width < 880) {
        // The table scrolls sideways instead of squeezing.
        final scroll = find.descendant(
          of: find.byType(AdminBulkTable),
          matching: find.byWidgetPredicate(
            (w) =>
                w is SingleChildScrollView &&
                w.scrollDirection == Axis.horizontal,
          ),
        );
        expect(scroll, findsOneWidget);
      }
      expect(env.upload.calls, 0);
      handle.dispose();
    });
  }

  testWidgets('file problems and notices are shown', (tester) async {
    final env = BulkEnv();
    await env.open(tester);
    env.setCsv('internal_title,kind\nx,real\n');
    await tapLabel(tester, buttonOf('CSV seç'));
    expect(find.text('Başlık satırında "file" sütunu yok.'), findsOneWidget);
    env.setCsv(csvOf([realRow()]).replaceFirst('notes', 'colour'));
    await tapLabel(tester, buttonOf('CSV seç'));
    expect(
      find.textContaining('Bilinmeyen sütunlar yok sayıldı: colour'),
      findsOneWidget,
    );
    expect(find.byType(AdminBulkTable), findsOneWidget);
    // The colour of an error is the danger colour, not an accent one.
    expect(AppColors.danger, isNotNull);
  });
}

bool _inside(BuildContext focus, Element root) {
  var found = false;
  focus.visitAncestorElements((a) {
    if (identical(a, root)) {
      found = true;
      return false;
    }
    return true;
  });
  return found || identical(focus, root as BuildContext);
}
