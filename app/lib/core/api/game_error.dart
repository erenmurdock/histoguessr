import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../auth/auth_gateway.dart';
import 'json_reader.dart';

/// Typed failure of a game API call. [code] is the server's constant message
/// (or a client-side tag) and is safe to show in dev tools.
sealed class GameError implements Exception {
  const GameError(this.code, {this.sqlState});

  final String code;
  final String? sqlState;

  /// Constant code (server `message`) -> error, e.g. `round_closed`.
  static const Map<String, GameError Function()> _byCode = {
    'not_authenticated': NotAuthenticated.new,
    'game_not_found': GameNotFound.new,
    'round_not_found': RoundNotFound.new,
    'invalid_era': InvalidEra.new,
    'invalid_region': InvalidRegion.new,
    'invalid_kind': InvalidKind.new,
    'invalid_time_limit': InvalidTimeLimit.new,
    'invalid_year': InvalidYear.new,
    'invalid_latitude': InvalidLatitude.new,
    'invalid_longitude': InvalidLongitude.new,
    'guess_incomplete': GuessIncomplete.new,
    'game_finished': GameFinished.new,
    'game_not_finished': GameNotFinished.new,
    'round_already_guessed': RoundAlreadyGuessed.new,
    'round_closed': RoundClosed.new,
    'no_more_hints': NoMoreHints.new,
    'hints_disabled': HintsDisabled.new,
    'not_enough_images': NotEnoughImages.new,
    'round_unavailable': RoundUnavailable.new,
    'mode_not_supported': ModeNotSupported.new,
    'not_anonymous': NotAnonymous.new,
    'not_permanent': NotPermanent.new,
    'too_many_tickets': TooManyTickets.new,
    'ticket_invalid': TicketInvalid.new,
    'confirm_mismatch': ConfirmMismatch.new,
    'reauth_required': ReauthRequired.new,
    'admin_account': AdminAccount.new,
    'admin_required': AdminRequired.new,
    'mfa_required': MfaRequired.new,
    'invalid_limit': InvalidLimit.new,
    'invalid_offset': InvalidOffset.new,
    'invalid_filter': InvalidFilter.new,
    'invalid_query': InvalidQuery.new,
  };

  /// Maps a PostgREST error (SQLSTATE [sqlState] + constant [message]).
  factory GameError.fromPostgrest(String? sqlState, String? message) {
    final known = _byCode[message];
    if (known != null) return known();
    // Postgres' own "permission denied" (no EXECUTE) is also 42501.
    if (sqlState == '42501') return const NotAuthenticated();
    // A `profiles` check constraint (display name rules, A7.3).
    if (sqlState == '23514') return const InvalidDisplayName();
    return UnknownGameError(message ?? 'unknown', sqlState: sqlState);
  }

  /// Maps anything thrown by a call.
  factory GameError.fromException(Object error) {
    if (error is GameError) return error;
    if (error is sb.PostgrestException) {
      return GameError.fromPostgrest(error.code, error.message);
    }
    if (error is ApiParseException) return ParseError(error.toString());
    if (error is sb.AuthException || error is AuthFailure) {
      return const NotAuthenticated();
    }
    if (error is TimeoutException) return const NetworkError();
    // dart:io's SocketException and package:http's ClientException cannot be
    // imported on every platform; match them by name.
    final type = error.runtimeType.toString();
    if (type.contains('SocketException') || type.contains('ClientException')) {
      return const NetworkError();
    }
    return UnknownGameError(type);
  }

  @override
  String toString() =>
      '$runtimeType($code${sqlState == null ? '' : ', $sqlState'})';
}

class NotAuthenticated extends GameError {
  const NotAuthenticated() : super('not_authenticated', sqlState: '42501');
}

class GameNotFound extends GameError {
  const GameNotFound() : super('game_not_found', sqlState: 'P0002');
}

class RoundNotFound extends GameError {
  const RoundNotFound() : super('round_not_found', sqlState: 'P0002');
}

class InvalidEra extends GameError {
  const InvalidEra() : super('invalid_era', sqlState: '22023');
}

class InvalidRegion extends GameError {
  const InvalidRegion() : super('invalid_region', sqlState: '22023');
}

class InvalidKind extends GameError {
  const InvalidKind() : super('invalid_kind', sqlState: '22023');
}

class InvalidTimeLimit extends GameError {
  const InvalidTimeLimit() : super('invalid_time_limit', sqlState: '22023');
}

class InvalidYear extends GameError {
  const InvalidYear() : super('invalid_year', sqlState: '22023');
}

class InvalidLatitude extends GameError {
  const InvalidLatitude() : super('invalid_latitude', sqlState: '22023');
}

class InvalidLongitude extends GameError {
  const InvalidLongitude() : super('invalid_longitude', sqlState: '22023');
}

class GuessIncomplete extends GameError {
  const GuessIncomplete() : super('guess_incomplete', sqlState: '22023');
}

class GameFinished extends GameError {
  const GameFinished() : super('game_finished', sqlState: '55000');
}

/// `get_game_summary` on a game that is not completed yet (A5.5).
class GameNotFinished extends GameError {
  const GameNotFinished() : super('game_not_finished', sqlState: '55000');
}

class RoundAlreadyGuessed extends GameError {
  const RoundAlreadyGuessed()
    : super('round_already_guessed', sqlState: '55000');
}

class RoundClosed extends GameError {
  const RoundClosed() : super('round_closed', sqlState: '55000');
}

class NoMoreHints extends GameError {
  const NoMoreHints() : super('no_more_hints', sqlState: '55000');
}

class HintsDisabled extends GameError {
  const HintsDisabled() : super('hints_disabled', sqlState: '55000');
}

class NotEnoughImages extends GameError {
  const NotEnoughImages() : super('not_enough_images', sqlState: '55000');
}

class RoundUnavailable extends GameError {
  const RoundUnavailable() : super('round_unavailable', sqlState: '55000');
}

class ModeNotSupported extends GameError {
  const ModeNotSupported() : super('mode_not_supported', sqlState: '55000');
}

/// `create_merge_ticket` by an account that is not a guest (A7.2).
class NotAnonymous extends GameError {
  const NotAnonymous() : super('not_anonymous', sqlState: '55000');
}

/// `claim_merge_ticket` by a guest (A7.2).
class NotPermanent extends GameError {
  const NotPermanent() : super('not_permanent', sqlState: '55000');
}

class TooManyTickets extends GameError {
  const TooManyTickets() : super('too_many_tickets', sqlState: '55000');
}

/// The one error for every unusable ticket: unknown, malformed, used,
/// expired, own, source no longer a guest (A7.2). Never says which.
class TicketInvalid extends GameError {
  const TicketInvalid() : super('ticket_invalid', sqlState: 'P0002');
}

/// `delete_my_account` without the constant confirmation (A7.3).
class ConfirmMismatch extends GameError {
  const ConfirmMismatch() : super('confirm_mismatch', sqlState: '22023');
}

/// The last sign-in is older than 15 minutes: sign in again first (A7.3).
class ReauthRequired extends GameError {
  const ReauthRequired() : super('reauth_required', sqlState: '55000');
}

/// An account with the admin role cannot be deleted here (A7.3).
class AdminAccount extends GameError {
  const AdminAccount() : super('admin_account', sqlState: '55000');
}

/// An admin RPC was called by someone who is not an admin: no session, a
/// guest, or no admin role (the server never says which, A8.1).
class AdminRequired extends GameError {
  const AdminRequired() : super('admin_required', sqlState: '42501');
}

/// An admin whose session is not MFA-verified (below aal2, A8.1).
class MfaRequired extends GameError {
  const MfaRequired() : super('mfa_required', sqlState: '42501');
}

class InvalidLimit extends GameError {
  const InvalidLimit() : super('invalid_limit', sqlState: '22023');
}

class InvalidOffset extends GameError {
  const InvalidOffset() : super('invalid_offset', sqlState: '22023');
}

/// `admin_list_images` got a status or kind that is not an allowed value
/// (A8.2).
class InvalidFilter extends GameError {
  const InvalidFilter() : super('invalid_filter', sqlState: '22023');
}

/// The search text is longer than 100 characters after trimming (A8.2).
class InvalidQuery extends GameError {
  const InvalidQuery() : super('invalid_query', sqlState: '22023');
}

/// The display name broke the rules (trim, 2-30 characters, no control
/// characters); checked on the client first, the database is the last word.
class InvalidDisplayName extends GameError {
  const InvalidDisplayName() : super('invalid_display_name', sqlState: '23514');
}

/// No connection / timeout; the request may or may not have reached the server.
class NetworkError extends GameError {
  const NetworkError() : super('network_error');
}

/// The response did not match the RPC contract.
class ParseError extends GameError {
  const ParseError(this.detail) : super('parse_error');

  final String detail;
}

/// A code this client does not know (kept for diagnostics).
class UnknownGameError extends GameError {
  const UnknownGameError(super.code, {super.sqlState});
}
