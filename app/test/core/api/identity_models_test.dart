import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/json_reader.dart';
import 'package:histoguessr/core/api/models/identity_models.dart';
import 'package:histoguessr/core/api/models/profile_models.dart';
import 'package:histoguessr/core/api/supabase_game_api.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

void main() {
  group('models', () {
    test('ProfileIdentity (set_profile answer)', () {
      final id = ProfileIdentity.fromJson({
        'display_name': 'Ada Bir',
        'avatar_id': 7,
        'nickname_set_at': '2026-11-26T10:00:00Z',
        'nickname': {
          'changes_left': 0,
          'next_change_at': '2026-12-20T10:00:00Z',
        },
      });
      expect(id.displayName, 'Ada Bir');
      expect(id.avatarId, 7);
      expect(id.nicknameSetAt, DateTime.utc(2026, 11, 26, 10));
      expect(id.changes.changesLeft, 0);
      expect(id.changes.nextChangeAt, DateTime.utc(2026, 12, 20, 10));
      expect(
        () => ProfileIdentity.fromJson({'display_name': 'x'}),
        throwsA(isA<ApiParseException>()),
      );
    });

    test('NicknameCheck: code -> typed error', () {
      final free = NicknameCheck.fromJson({
        'available': true,
        'code': null,
        'normalized': 'Ada Bir',
      });
      expect(free.error, isNull);
      for (final (code, type) in [
        ('nickname_taken', isA<NicknameTaken>()),
        ('nickname_reserved', isA<NicknameReserved>()),
        ('nickname_invalid', isA<NicknameInvalid>()),
        ('nickname_rate_limited', isA<NicknameRateLimited>()),
      ]) {
        final c = NicknameCheck.fromJson({
          'available': false,
          'code': code,
          'normalized': 'x',
        });
        expect(c.error, type, reason: code);
      }
    });

    test('MyProfile: needsSetup until a nickname was chosen', () {
      expect(
        MyProfile.fromJson({
          'display_name': 'Kâşif1234',
          'avatar_id': 4,
          'nickname_set_at': null,
        }).needsSetup,
        isTrue,
      );
      expect(
        MyProfile.fromJson({
          'display_name': 'Ada',
          'avatar_id': 4,
          'nickname_set_at': '2026-11-26T10:00:00Z',
        }).needsSetup,
        isFalse,
      );
    });

    test('ProfileOverview reads the A11.0a fields and works without them', () {
      final base = <String, Object?>{
        'stats': {
          'games_played': 0,
          'average_score': null,
          'best_score': null,
          'daily_streak': 0,
        },
        'eras': <Object?>[],
        'recent': <Object?>[],
      };
      final with11 = ProfileOverview.fromJson({
        ...base,
        'profile': {
          'display_name': 'Ada',
          'created_at': '2026-03-14T10:00:00Z',
          'avatar_id': 9,
          'nickname_set_at': '2026-03-14T10:00:00Z',
          'nickname': {'changes_left': 2, 'next_change_at': null},
        },
      });
      expect(with11.avatarId, 9);
      expect(with11.changes?.changesLeft, 2);
      final old = ProfileOverview.fromJson({
        ...base,
        'profile': {
          'display_name': 'Ada',
          'created_at': '2026-03-14T10:00:00Z',
        },
      });
      expect(old.avatarId, isNull);
      expect(old.changes, isNull);
    });
  });

  group('SupabaseGameApi', () {
    test('set_profile / check_nickname: RPC names and parameters', () async {
      final calls = <(String, Map<String, dynamic>)>[];
      final api = SupabaseGameApi((fn, params) async {
        calls.add((fn, params));
        return switch (fn) {
          'set_profile' => {
            'display_name': 'Ada Bir',
            'avatar_id': 2,
            'nickname_set_at': '2026-11-26T10:00:00Z',
            'nickname': {'changes_left': 3, 'next_change_at': null},
          },
          _ => {'available': true, 'code': null, 'normalized': 'Ada Bir'},
        };
      });
      await api.setProfile(displayName: 'Ada Bir', avatarId: 2);
      await api.setProfile(avatarId: 5);
      await api.checkNickname('Ada Bir');
      expect(calls.map((c) => c.$1), [
        'set_profile',
        'set_profile',
        'check_nickname',
      ]);
      expect(calls[0].$2, {'p_display_name': 'Ada Bir', 'p_avatar_id': 2});
      expect(calls[1].$2, {'p_display_name': null, 'p_avatar_id': 5});
      expect(calls[2].$2, {'p_name': 'Ada Bir'});
    });

    test('server codes map to the A11.0a errors', () async {
      for (final (state, code, type) in [
        ('22023', 'nickname_invalid', isA<NicknameInvalid>()),
        ('22023', 'nickname_reserved', isA<NicknameReserved>()),
        ('55000', 'nickname_taken', isA<NicknameTaken>()),
        ('55000', 'nickname_rate_limited', isA<NicknameRateLimited>()),
        ('55000', 'nickname_check_limited', isA<NicknameCheckLimited>()),
        ('22023', 'avatar_invalid', isA<AvatarInvalid>()),
        ('55000', 'not_permanent', isA<NotPermanent>()),
      ]) {
        final api = SupabaseGameApi(
          (fn, p) async =>
              throw sb.PostgrestException(message: code, code: state),
        );
        await expectLater(
          api.setProfile(displayName: 'x'),
          throwsA(type),
          reason: code,
        );
      }
    });

    test('getMyProfile reads the own row; no row = null', () async {
      Map<String, dynamic>? row = {
        'display_name': 'Ada',
        'avatar_id': 3,
        'nickname_set_at': null,
      };
      final api = SupabaseGameApi(
        (fn, p) async => null,
        null,
        null,
        null,
        null,
        () async => row,
      );
      final p = await api.getMyProfile();
      expect(p?.avatarId, 3);
      expect(p?.needsSetup, isTrue);
      row = null;
      expect(await api.getMyProfile(), isNull);
    });
  });
}
