import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/json_reader.dart';
import 'package:histoguessr/core/api/models/admin_models.dart';
import 'package:histoguessr/core/api/supabase_game_api.dart';

Map<String, dynamic> imageJson({bool answer = true}) => {
  'id': 'i1',
  'kind': 'ai',
  'status': 'published',
  'era_id': 'ancient',
  'region_id': 'europe',
  'country_code': 'GR',
  'storage_key': '0123456789abcdef0123456789abcdef.webp',
  'width': 1600,
  'height': 1000,
  'internal_title': 'Akropolis',
  'ai_checks': {'clothing': true, 'architecture': true, 'objects_text': false},
  'created_at': '2026-11-01T10:00:00+00:00',
  'updated_at': '2026-11-02T10:00:00+00:00',
  'hint_count': 3,
  'answer': answer
      ? {
          'year_min': -450,
          'year_max': -430,
          'lat': 37.97,
          'lng': 23.72,
          'acceptance_radius_km': 1.5,
          'location_label_tr': 'Atina',
          'location_label_en': 'Athens',
          'result_title_tr': 'Akropolis',
          'result_title_en': 'Acropolis',
          'source_url': null,
          'author': null,
          'license': null,
          'ai_model': 'm',
          'ai_prompt': 'p',
          'ai_generated_on': '2026-01-02',
        }
      : null,
};

void main() {
  test('AdminStatus parses and knows aal2', () {
    final s = AdminStatus.fromJson({
      'is_admin': true,
      'mfa_enrolled': true,
      'aal': 'aal2',
    });
    expect(s.isAdmin && s.mfaEnrolled && s.isAal2, isTrue);
    final none = AdminStatus.fromJson({
      'is_admin': false,
      'mfa_enrolled': false,
      'aal': null,
    });
    expect(none.aal, isNull);
    expect(none.isAal2, isFalse);
  });

  test('AdminStatus is strict about the contract', () {
    expect(
      () => AdminStatus.fromJson({'is_admin': true}),
      throwsA(isA<ApiParseException>()),
    );
    expect(() => AdminStatus.fromJson(null), throwsA(isA<ApiParseException>()));
  });

  test('AdminImagePage parses a page with and without an answer', () {
    final page = AdminImagePage.fromJson({
      'total': 3,
      'limit': 2,
      'offset': 0,
      'items': [imageJson(), imageJson(answer: false)],
    });
    expect(page.items, hasLength(2));
    expect(page.items.first.isAi, isTrue);
    expect(page.items.first.answer!.yearMin, -450);
    expect(page.items.first.aiChecks.objectsText, isFalse);
    expect(page.items.last.answer, isNull);
    expect(page.hasNext, isTrue);
    expect(page.hasPrevious, isFalse);
  });

  test('a missing field names its path', () {
    final bad = imageJson()..remove('hint_count');
    try {
      AdminImagePage.fromJson({
        'total': 1,
        'limit': 50,
        'offset': 0,
        'items': [bad],
      });
      fail('should throw');
    } on ApiParseException catch (e) {
      expect(e.path, contains('hint_count'));
    }
  });

  group('SupabaseGameApi', () {
    test('getAdminStatus calls get_admin_status without arguments', () async {
      String? fn;
      Map<String, dynamic>? params;
      final api = SupabaseGameApi((f, p) async {
        fn = f;
        params = p;
        return {'is_admin': false, 'mfa_enrolled': false, 'aal': 'aal1'};
      });
      final s = await api.getAdminStatus();
      expect(fn, 'get_admin_status');
      expect(params, isEmpty);
      expect(s.isAdmin, isFalse);
    });

    test('adminListImages sends limit and offset only', () async {
      String? fn;
      Map<String, dynamic>? params;
      final api = SupabaseGameApi((f, p) async {
        fn = f;
        params = p;
        return {'total': 0, 'limit': 20, 'offset': 40, 'items': []};
      });
      final page = await api.adminListImages(limit: 20, offset: 40);
      expect(fn, 'admin_list_images');
      expect(params, {'p_limit': 20, 'p_offset': 40});
      expect(page.items, isEmpty);
    });
  });

  group('GameError codes', () {
    test('admin codes map to their own types', () {
      GameError of(String code, String state) =>
          GameError.fromPostgrest(state, code);
      expect(of('admin_required', '42501'), isA<AdminRequired>());
      expect(of('mfa_required', '42501'), isA<MfaRequired>());
      expect(of('invalid_limit', '22023'), isA<InvalidLimit>());
      expect(of('invalid_offset', '22023'), isA<InvalidOffset>());
      // Postgres' own "permission denied" is still just "not signed in".
      expect(
        GameError.fromPostgrest('42501', 'permission denied for function x'),
        isA<NotAuthenticated>(),
      );
    });
  });
}
