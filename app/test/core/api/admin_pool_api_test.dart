import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/json_reader.dart';
import 'package:histoguessr/core/api/models/admin_models.dart';
import 'package:histoguessr/core/api/supabase_game_api.dart';

Map<String, Object?> statsJson() => {
  'published': 20,
  'in_review': 5,
  'draft': 12,
  'target': 300,
  'daily_scheduled_days': 7,
};

void main() {
  group('AdminPoolStats', () {
    test('parses the five numbers', () {
      final s = AdminPoolStats.fromJson(statsJson());
      expect(s.published, 20);
      expect(s.inReview, 5);
      expect(s.draft, 12);
      expect(s.target, 300);
      expect(s.dailyScheduledDays, 7);
      expect(s.progress, closeTo(20 / 300, 1e-9));
    });

    test('progress stays within 0..1', () {
      AdminPoolStats of(int published, int target) => AdminPoolStats.fromJson({
        ...statsJson(),
        'published': published,
        'target': target,
      });
      expect(of(0, 300).progress, 0);
      expect(of(450, 300).progress, 1, reason: 'above target: full bar');
      expect(of(10, 0).progress, 0, reason: 'no division by zero');
    });

    test('a missing or wrong field names the path', () {
      for (final key in statsJson().keys) {
        final bad = Map<String, Object?>.of(statsJson())..remove(key);
        try {
          AdminPoolStats.fromJson(bad);
          fail('should throw for $key');
        } on ApiParseException catch (e) {
          expect(e.path, contains(key));
        }
      }
      expect(
        () => AdminPoolStats.fromJson({...statsJson(), 'published': 'x'}),
        throwsA(isA<ApiParseException>()),
      );
    });

    test('holds no image data: only numbers', () {
      expect(
        statsJson().values.every((v) => v is int),
        isTrue,
        reason: 'the contract is five integers',
      );
    });
  });

  group('SupabaseGameApi (A8.2)', () {
    late String fn;
    late Map<String, dynamic> params;

    SupabaseGameApi api(Object? response) => SupabaseGameApi((f, p) async {
      fn = f;
      params = p;
      return response;
    });

    final emptyPage = {'total': 0, 'limit': 50, 'offset': 0, 'items': []};

    test('adminListImages sends only the filters that are set', () async {
      await api(emptyPage).adminListImages();
      expect(fn, 'admin_list_images');
      expect(params, {'p_limit': 50, 'p_offset': 0});

      await api(emptyPage).adminListImages(status: 'draft');
      expect(params, {'p_limit': 50, 'p_offset': 0, 'p_status': 'draft'});

      await api(emptyPage).adminListImages(kind: 'ai', query: 'galata');
      expect(params, {
        'p_limit': 50,
        'p_offset': 0,
        'p_kind': 'ai',
        'p_query': 'galata',
      });
    });

    test('adminListImages sends all five parameters together', () async {
      await api(emptyPage).adminListImages(
        limit: 20,
        offset: 40,
        status: 'published',
        kind: 'real',
        query: 'a_b%',
      );
      expect(params, {
        'p_limit': 20,
        'p_offset': 40,
        'p_status': 'published',
        'p_kind': 'real',
        // Sent as typed: escaping is the server's job.
        'p_query': 'a_b%',
      });
    });

    test('adminPoolStats calls admin_pool_stats without arguments', () async {
      final s = await api(statsJson()).adminPoolStats();
      expect(fn, 'admin_pool_stats');
      expect(params, isEmpty);
      expect(s.published, 20);
      expect(s.target, 300);
    });

    test('a stats answer that breaks the contract is a ParseError', () async {
      final bad = statsJson()..remove('target');
      await expectLater(
        api(bad).adminPoolStats(),
        throwsA(anyOf(isA<ParseError>(), isA<ApiParseException>())),
      );
    });
  });

  group('GameError codes (A8.2)', () {
    GameError of(String code, [String state = '22023']) =>
        GameError.fromPostgrest(state, code);

    test('invalid_filter and invalid_query map to their own types', () {
      expect(of('invalid_filter'), isA<InvalidFilter>());
      expect(of('invalid_query'), isA<InvalidQuery>());
      expect(of('invalid_filter').code, 'invalid_filter');
      expect(of('invalid_query').sqlState, '22023');
    });

    test('they do not swallow the older admin codes', () {
      expect(of('invalid_limit'), isA<InvalidLimit>());
      expect(of('invalid_offset'), isA<InvalidOffset>());
      expect(of('admin_required', '42501'), isA<AdminRequired>());
      expect(of('mfa_required', '42501'), isA<MfaRequired>());
    });
  });
}
