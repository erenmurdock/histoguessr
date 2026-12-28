@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/admin_models.dart';

import '../features/admin/image_form/image_form_env.dart';
import '../features/admin/image_form/image_form_test.dart'
    show existing, tapButton, typeInto;
import '../helpers/fake_game_api.dart';
import '../helpers/golden_helpers.dart';

/// Admin image form (A8.3c-3): a new image, a filled real photo, an AI image,
/// a locked (published) image and the conflict notice, at 1440 and 390 px
/// wide. The window is tall enough to show the whole page (no cut-off
/// goldens). The map is the fake one. Regenerate ONLY this file:
/// `flutter test --update-goldens test/goldens/admin_image_form_golden_test.dart`.
const Size _wide = Size(1440, 3200);
const Size _narrow = Size(390, 5900);

final List<Object> _hints = [
  for (var i = 1; i <= 3; i++)
    {
      'title_tr': 'İpucu $i',
      'title_en': 'Hint $i',
      'body_tr': 'Bu karedeki $i. ipucunun açıklaması.',
      'body_en': 'Explanation of hint $i of this frame.',
    },
];

Map<String, Object?> _answer({bool ai = false}) => {
  'year_min': 1881,
  'year_max': 1885,
  'lat': 41.0201,
  'lng': 28.9742,
  'acceptance_radius_km': 3.5,
  'location_label_tr': 'Galata Köprüsü, İstanbul',
  'location_label_en': 'Galata Bridge, Istanbul',
  'result_title_tr': 'Galata Köprüsü',
  'result_title_en': 'Galata Bridge',
  'source_url': ai ? null : 'https://example.org/galata',
  'author': ai ? null : 'Sébah & Joaillier',
  'license': ai ? null : 'Public Domain',
  'source_name': ai ? null : 'Kütüphane Arşivi',
  'ai_model': ai ? 'Imagen 4' : null,
  'ai_prompt': ai ? 'Galata Köprüsü, 1880, sepya fotoğraf' : null,
  'ai_generated_on': ai ? '2026-11-02' : null,
  'story_tr': 'Köprü 1875\'te açıldı ve Haliç\'in iki yakasını bağladı.',
  'story_en': null,
  'story_source_url': null,
  'theme_tags': <String>['kopru', 'istanbul'],
};

Future<FormEnv> _open(
  WidgetTester tester,
  AdminImageDetail detail,
  Size size,
) async {
  final env = FormEnv(initialLocation: existing);
  env.api.adminDetail = detail;
  await env.open(tester, size: size);
  await env.settleMore(tester);
  return env;
}

Future<void> _golden(WidgetTester tester, String name) async {
  // Decoded outside the fake clock: without this the photo shows only when an
  // earlier test has left it in the image cache.
  await precacheImages(tester);
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('$name.png'));
}

void main() {
  setUpAll(loadGoldenFonts);

  for (final (suffix, size) in [('desktop', _wide), ('mobile', _narrow)]) {
    testWidgets('admin_form_new_$suffix', (tester) async {
      final env = FormEnv();
      await env.open(tester, size: size);
      await env.settleMore(tester);
      await _golden(tester, 'admin_form_new_$suffix');
    });

    testWidgets('admin_form_real_$suffix', (tester) async {
      await _open(
        tester,
        makeAdminDetail(
          status: 'review',
          hints: _hints,
          answerJson: _answer(),
          publishProblems: const ['story_missing'],
          width: 1600,
          height: 1067,
        ),
        size,
      );
      await _golden(tester, 'admin_form_real_$suffix');
    });

    testWidgets('admin_form_ai_$suffix', (tester) async {
      await _open(
        tester,
        makeAdminDetail(
          kind: 'ai',
          hints: _hints.take(2).toList(),
          answerJson: _answer(ai: true),
          aiChecks: const {
            'clothing': true,
            'architecture': false,
            'objects_text': false,
          },
          publishProblems: const ['hints_missing', 'ai_checks_missing'],
          width: 1000,
          height: 1600,
        ),
        size,
      );
      await _golden(tester, 'admin_form_ai_$suffix');
    });

    testWidgets('admin_form_locked_$suffix', (tester) async {
      await _open(
        tester,
        makeAdminDetail(
          status: 'published',
          inUse: true,
          hints: _hints,
          answerJson: _answer(),
        ),
        size,
      );
      await _golden(tester, 'admin_form_locked_$suffix');
    });

    testWidgets('admin_form_conflict_$suffix', (tester) async {
      final env = await _open(
        tester,
        makeAdminDetail(hints: _hints, answerJson: _answer()),
        size,
      );
      env.api.adminWriteError = const AdminImageError('stale_image', '55000');
      await typeInto(tester, 'Başlık', 'Galata Köprüsü (düzeltildi)');
      await tapButton(tester, 'Taslak olarak kaydet');
      await env.settleMore(tester);
      await _golden(tester, 'admin_form_conflict_$suffix');
    });

    testWidgets('admin_form_archived_$suffix', (tester) async {
      await _open(
        tester,
        makeAdminDetail(archived: true, hints: _hints, answerJson: _answer()),
        size,
      );
      await _golden(tester, 'admin_form_archived_$suffix');
    });
  }
}
