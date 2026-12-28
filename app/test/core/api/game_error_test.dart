import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/json_reader.dart';
import 'package:histoguessr/l10n/app_localizations_en.dart';
import 'package:histoguessr/l10n/app_localizations_tr.dart';
import 'package:histoguessr/l10n/game_error_l10n.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

void main() {
  final table = <String, (String, Type)>{
    'not_authenticated': ('42501', NotAuthenticated),
    'game_not_found': ('P0002', GameNotFound),
    'round_not_found': ('P0002', RoundNotFound),
    'invalid_era': ('22023', InvalidEra),
    'invalid_region': ('22023', InvalidRegion),
    'invalid_kind': ('22023', InvalidKind),
    'invalid_time_limit': ('22023', InvalidTimeLimit),
    'invalid_year': ('22023', InvalidYear),
    'invalid_latitude': ('22023', InvalidLatitude),
    'invalid_longitude': ('22023', InvalidLongitude),
    'guess_incomplete': ('22023', GuessIncomplete),
    'game_finished': ('55000', GameFinished),
    'game_not_finished': ('55000', GameNotFinished),
    'round_already_guessed': ('55000', RoundAlreadyGuessed),
    'round_closed': ('55000', RoundClosed),
    'no_more_hints': ('55000', NoMoreHints),
    'hints_disabled': ('55000', HintsDisabled),
    'not_enough_images': ('55000', NotEnoughImages),
    'round_unavailable': ('55000', RoundUnavailable),
    'mode_not_supported': ('55000', ModeNotSupported),
    // A13.4 room mode.
    'room_not_found': ('P0002', RoomNotFound),
    'player_not_found': ('P0002', PlayerNotFound),
    'not_room_owner': ('55000', NotRoomOwner),
    'room_not_in_lobby': ('55000', RoomNotInLobby),
    'room_closed': ('55000', RoomIsClosed),
    'not_guest': ('55000', NotGuest),
    'cannot_kick_self': ('55000', CannotKickSelf),
    'room_create_limited': ('55000', RoomCreateLimited),
    'room_unavailable': ('55000', RoomUnavailable),
    'not_enough_players': ('55000', NotEnoughPlayers),
    'room_expiring': ('55000', RoomExpiring),
    'too_early': ('55000', TooEarly),
    'invalid_ready': ('22023', InvalidReady),
  };

  for (final e in table.entries) {
    test('maps ${e.key}', () {
      final err = GameError.fromException(
        sb.PostgrestException(message: e.key, code: e.value.$1),
      );
      expect(err.runtimeType, e.value.$2);
      expect(err.code, e.key);
    });
  }

  test('postgres permission denied (no EXECUTE) is not_authenticated', () {
    final err = GameError.fromException(
      const sb.PostgrestException(
        message: 'permission denied for function x',
        code: '42501',
      ),
    );
    expect(err, isA<NotAuthenticated>());
  });

  test('unknown code is kept for diagnostics', () {
    final err = GameError.fromException(
      const sb.PostgrestException(message: 'brand_new', code: '55000'),
    );
    expect(err, isA<UnknownGameError>());
    expect(err.code, 'brand_new');
    expect(err.sqlState, '55000');
  });

  test('network problems are a separate error', () {
    expect(
      GameError.fromException(const SocketException('x')),
      isA<NetworkError>(),
    );
    expect(GameError.fromException(TimeoutException('x')), isA<NetworkError>());
  });

  test('parse failures and passthrough', () {
    expect(
      GameError.fromException(const ApiParseException('a.b', 'string')),
      isA<ParseError>(),
    );
    const own = GameFinished();
    expect(GameError.fromException(own), same(own));
  });

  test('every error has a TR and EN message', () {
    final errors = <GameError>[
      for (final e in table.keys) GameError.fromPostgrest(table[e]!.$1, e),
      const NetworkError(),
      const ParseError('x'),
      const UnknownGameError('zzz'),
    ];
    final tr = AppLocalizationsTr();
    final en = AppLocalizationsEn();
    for (final err in errors) {
      expect(tr.messageFor(err), isNotEmpty, reason: '$err tr');
      expect(en.messageFor(err), isNotEmpty, reason: '$err en');
    }
  });
}
