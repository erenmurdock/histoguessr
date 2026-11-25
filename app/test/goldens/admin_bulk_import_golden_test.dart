@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/upload/upload_error.dart';

import '../features/admin/bulk_import/bulk_screen_test.dart'
    show buttonOf, openLoaded, surfaceOf, tapLabel;
import '../features/admin/bulk_import/bulk_test_env.dart';
import '../helpers/golden_helpers.dart';

/// Admin bulk import (A8.4): the empty page, the preview table and the
/// result after a run, at 1440 and 390 px wide. The window is tall enough to
/// show the whole page. Regenerate ONLY this file:
/// `flutter test --update-goldens test/goldens/admin_bulk_import_golden_test.dart`.
void main() {
  setUpAll(loadGoldenFonts);

  for (final (suffix, wide) in const [('desktop', true), ('mobile', false)]) {
    final empty = wide ? const Size(1440, 640) : const Size(390, 980);
    final full = wide ? const Size(1440, 1180) : const Size(390, 1900);

    testWidgets('admin_bulk_empty_$suffix', (tester) async {
      final env = BulkEnv();
      await env.open(tester, size: empty);
      await env.settleMore(tester);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('admin_bulk_empty_$suffix.png'),
      );
    });

    testWidgets('admin_bulk_preview_$suffix', (tester) async {
      await openLoaded(tester, size: full);
      await tapLabel(tester, surfaceOf('Satır 1'));
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('admin_bulk_preview_$suffix.png'),
      );
    });

    testWidgets('admin_bulk_result_$suffix', (tester) async {
      final env = await openLoaded(tester, size: full);
      env.upload.script.add(const ImageUploadError('thumb_mismatch'));
      await tapLabel(tester, surfaceOf('Hepsini seç'));
      await tapLabel(tester, buttonOf('3 satırı taslak olarak ekle'));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('admin_bulk_result_$suffix.png'),
      );
    });
  }
}
