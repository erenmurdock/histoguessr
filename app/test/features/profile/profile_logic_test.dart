import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/json_reader.dart';
import 'package:histoguessr/core/api/models/profile_models.dart';
import 'package:histoguessr/core/api/supabase_game_api.dart';
import 'package:histoguessr/features/profile/confirm_word.dart';

void main() {
  group('confirmWordMatches', () {
    test('Turkish word: case and dotted / dotless i do not matter', () {
      for (final typed in ['SİL', 'sil', 'Sil', 'SIL', ' sil ', 'sıl']) {
        expect(confirmWordMatches(typed, 'SİL'), isTrue, reason: typed);
      }
    });

    test('English word', () {
      for (final typed in ['DELETE', 'delete', ' Delete ']) {
        expect(confirmWordMatches(typed, 'DELETE'), isTrue, reason: typed);
      }
    });

    test('everything else is refused', () {
      for (final typed in [
        '',
        ' ',
        'x',
        'si',
        'silx',
        'del',
        'deletee',
        'SİL!',
      ]) {
        expect(confirmWordMatches(typed, 'SİL'), isFalse, reason: typed);
      }
      expect(confirmWordMatches('', ''), isFalse);
    });
  });

  group('ProfileOverview.fromJson', () {
    Map<String, dynamic> json() => {
      'profile': {'display_name': 'Ada', 'created_at': '2026-03-14T10:00:00Z'},
      'stats': <String, Object?>{
        'games_played': 3,
        'average_score': 20000,
        'best_score': 30000,
        'daily_streak': 2,
      },
      'eras': [
        {'era_id': 'ancient', 'average_round_score': null, 'rounds': 0},
        {'era_id': 'modern', 'average_round_score': 5100, 'rounds': 4},
      ],
      'recent': [
        {
          'game_id': 'g1',
          'mode': 'daily',
          'daily_date': '2026-11-18',
          'finished_at': '2026-11-18T10:00:00Z',
          'total_score': 31000,
          'filters': {'era_ids': [], 'region_id': null, 'kind': null},
        },
        {
          'game_id': 'g2',
          'mode': 'free',
          'daily_date': null,
          'finished_at': '2026-11-17T10:00:00Z',
          'total_score': 18000,
          'filters': {
            'era_ids': ['ancient'],
            'region_id': 'europe',
            'kind': 'real',
          },
        },
      ],
    };

    test('parses every block', () {
      final o = ProfileOverview.fromJson(json());
      expect(o.displayName, 'Ada');
      expect(o.gamesPlayed, 3);
      expect(o.averageScore, 20000);
      expect(o.dailyStreak, 2);
      expect(o.eras.first.averageRoundScore, isNull);
      expect(o.eras.last.rounds, 4);
      expect(o.recent.first.isDaily, isTrue);
      expect(o.recent.last.eraIds, ['ancient']);
      expect(o.recent.last.regionId, 'europe');
      expect(o.hasGames, isTrue);
    });

    test('an empty account has null numbers', () {
      final j = json();
      (j['stats'] as Map)
        ..['games_played'] = 0
        ..['average_score'] = null
        ..['best_score'] = null;
      final o = ProfileOverview.fromJson(j);
      expect(o.hasGames, isFalse);
      expect(o.averageScore, isNull);
      expect(o.bestScore, isNull);
    });

    test('a wrong shape is a parse error', () {
      final j = json()..remove('stats');
      expect(
        () => ProfileOverview.fromJson(j),
        throwsA(isA<ApiParseException>()),
      );
    });
  });

  group('API plumbing', () {
    test('RPC names; the delete confirmation is the constant', () async {
      final calls = <(String, Map<String, dynamic>)>[];
      final api = SupabaseGameApi((fn, params) async {
        calls.add((fn, params));
        return switch (fn) {
          'export_my_data' => {'version': 1},
          _ => null,
        };
      });
      expect(await api.exportMyData(), {'version': 1});
      await api.deleteMyAccount();
      expect(calls[0].$1, 'export_my_data');
      expect(calls[1].$1, 'delete_my_account');
      expect(calls[1].$2, {'p_confirm': 'DELETE'});
    });

    test('profile writes: only the locale goes to the writer (A11.0a: the '
        'name is an RPC), 0 rows is refused', () async {
      final written = <Map<String, dynamic>>[];
      var rows = 1;
      final api = SupabaseGameApi((fn, p) async => null, null, null, null, (
        values,
      ) async {
        written.add(values);
        return rows;
      });
      await api.updateProfileLocale('en');
      expect(written, [
        {'locale': 'en'},
      ]);
      rows = 0;
      await expectLater(
        api.updateProfileLocale('tr'),
        throwsA(isA<NotAuthenticated>()),
      );
    });

    test('server codes map to typed errors', () {
      expect(
        GameError.fromPostgrest('22023', 'confirm_mismatch'),
        isA<ConfirmMismatch>(),
      );
      expect(
        GameError.fromPostgrest('55000', 'reauth_required'),
        isA<ReauthRequired>(),
      );
      expect(
        GameError.fromPostgrest('55000', 'admin_account'),
        isA<AdminAccount>(),
      );
      expect(
        GameError.fromPostgrest('23514', 'new row violates check constraint'),
        isA<InvalidDisplayName>(),
      );
      expect(
        GameError.fromPostgrest('55000', 'not_permanent'),
        isA<NotPermanent>(),
      );
    });
  });
}
