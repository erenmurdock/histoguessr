import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/json_reader.dart';
import 'package:histoguessr/core/api/models/admin_models.dart';
import 'package:histoguessr/core/api/supabase_game_api.dart';

void main() {
  const idA = '11111111-2222-4333-8444-555555555555';
  const idB = '11111111-2222-4333-8444-666666666666';

  group('AdminDeleteResult', () {
    test('parses deleted ids, skipped entries and the queue size', () {
      final r = AdminDeleteResult.fromJson({
        'deleted': [idA],
        'skipped': [
          {'id': idB, 'code': 'image_not_deletable'},
        ],
        'cleanup_pending': 2,
      });
      expect(r.deleted, [idA]);
      expect(r.skipped.single.id, idB);
      expect(r.skipped.single.code, 'image_not_deletable');
      expect(r.cleanupPending, 2);
    });

    test('empty lists are fine', () {
      final r = AdminDeleteResult.fromJson({
        'deleted': <String>[],
        'skipped': <Object>[],
        'cleanup_pending': 0,
      });
      expect(r.deleted, isEmpty);
      expect(r.skipped, isEmpty);
    });

    test('a missing field names its path', () {
      for (final key in ['skipped', 'cleanup_pending']) {
        final bad = <String, Object?>{
          'deleted': <String>[],
          'skipped': <Object>[],
          'cleanup_pending': 0,
        }..remove(key);
        try {
          AdminDeleteResult.fromJson(bad);
          fail('should throw for $key');
        } on ApiParseException catch (e) {
          expect(e.path, contains(key));
        }
      }
    });
  });

  group('adminDeleteDraftImages', () {
    test('calls the RPC with exactly the ids and nothing else', () async {
      late String fn;
      late Map<String, dynamic> params;
      final api = SupabaseGameApi((f, p) async {
        fn = f;
        params = p;
        return {
          'deleted': [idA],
          'skipped': [],
          'cleanup_pending': 1,
        };
      });
      final r = await api.adminDeleteDraftImages([idA, idB]);
      expect(fn, 'admin_delete_draft_images');
      expect(params, {
        'p_image_ids': [idA, idB],
      });
      expect(r.deleted, [idA]);
    });

    test('an off-contract answer is a parse error, not a crash', () async {
      final api = SupabaseGameApi((f, p) async => {'deleted': 'x'});
      expect(
        () => api.adminDeleteDraftImages([idA]),
        throwsA(isA<ParseError>()),
      );
    });
  });

  group('error codes', () {
    test(
      'invalid_ids / image_not_deletable / image_in_use are admin errors',
      () {
        for (final (code, state) in [
          ('invalid_ids', '22023'),
          ('image_not_deletable', '55000'),
          ('image_in_use', '55000'),
        ]) {
          final e = GameError.fromPostgrest(state, code);
          expect(e, isA<AdminImageError>(), reason: code);
          expect((e as AdminImageError).code, code);
        }
      },
    );
  });
}
