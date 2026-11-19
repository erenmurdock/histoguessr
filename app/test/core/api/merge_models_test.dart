import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/json_reader.dart';
import 'package:histoguessr/core/api/models/merge_models.dart';
import 'package:histoguessr/core/api/supabase_game_api.dart';

void main() {
  test('MergeResult parses the RPC answer', () {
    final r = MergeResult.fromJson({
      'moved_games': 3,
      'skipped_daily_dates': ['2026-11-19'],
    });
    expect(r.movedGames, 3);
    expect(r.skippedDailyDates, ['2026-11-19']);
  });

  test('MergeResult rejects a wrong shape', () {
    expect(
      () => MergeResult.fromJson({'skipped_daily_dates': []}),
      throwsA(isA<ApiParseException>()),
    );
  });

  test('error codes map to typed errors', () {
    expect(
      GameError.fromPostgrest('P0002', 'ticket_invalid'),
      isA<TicketInvalid>(),
    );
    expect(
      GameError.fromPostgrest('55000', 'not_anonymous'),
      isA<NotAnonymous>(),
    );
    expect(
      GameError.fromPostgrest('55000', 'not_permanent'),
      isA<NotPermanent>(),
    );
    expect(
      GameError.fromPostgrest('55000', 'too_many_tickets'),
      isA<TooManyTickets>(),
    );
  });

  test('RPC names and parameters', () async {
    final calls = <(String, Map<String, dynamic>)>[];
    final token = 'ab' * 32;
    final api = SupabaseGameApi((fn, params) async {
      calls.add((fn, params));
      return fn == 'create_merge_ticket'
          ? token
          : {'moved_games': 1, 'skipped_daily_dates': []};
    });
    expect(await api.createMergeTicket(), token);
    expect((await api.claimMergeTicket(token)).movedGames, 1);
    expect(calls[0].$1, 'create_merge_ticket');
    expect(calls[0].$2, isEmpty);
    expect(calls[1].$1, 'claim_merge_ticket');
    expect(calls[1].$2, {'p_token': token});
  });

  test('a malformed ticket answer is a ParseError (never echoed)', () async {
    final api = SupabaseGameApi((fn, params) async => 'SECRET-not-hex');
    await expectLater(api.createMergeTicket(), throwsA(isA<ParseError>()));
  });

  test('ticket errors from PostgREST become typed errors', () async {
    final api = SupabaseGameApi(
      (fn, params) async => throw const TicketInvalid(),
    );
    await expectLater(api.claimMergeTicket('x'), throwsA(isA<TicketInvalid>()));
  });
}
