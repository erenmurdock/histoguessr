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
    'nickname_invalid': NicknameInvalid.new,
    'nickname_reserved': NicknameReserved.new,
    'nickname_taken': NicknameTaken.new,
    'nickname_rate_limited': NicknameRateLimited.new,
    'nickname_check_limited': NicknameCheckLimited.new,
    'avatar_invalid': AvatarInvalid.new,
    'room_not_found': RoomNotFound.new,
    'player_not_found': PlayerNotFound.new,
    'not_room_owner': NotRoomOwner.new,
    'room_not_in_lobby': RoomNotInLobby.new,
    'room_closed': RoomIsClosed.new,
    'not_guest': NotGuest.new,
    'cannot_kick_self': CannotKickSelf.new,
    'room_create_limited': RoomCreateLimited.new,
    'room_unavailable': RoomUnavailable.new,
    'not_enough_players': NotEnoughPlayers.new,
    'room_expiring': RoomExpiring.new,
    'too_early': TooEarly.new,
    'invalid_ready': InvalidReady.new,
  };

  /// A8.3 admin image authoring codes -> their SQLSTATE. All of them are one
  /// type, [AdminImageError]; the form switches on [code].
  static const Map<String, String> adminImageCodes = {
    'invalid_field': '22023',
    'required_field_missing': '22023',
    'invalid_country': '22023',
    'invalid_internal_title': '22023',
    'invalid_radius': '22023',
    'invalid_location_label': '22023',
    'invalid_result_title': '22023',
    'invalid_url': '22023',
    'invalid_author': '22023',
    'invalid_license': '22023',
    'invalid_source_name': '22023',
    'invalid_ai_model': '22023',
    'invalid_ai_prompt': '22023',
    'invalid_ai_date': '22023',
    'invalid_story': '22023',
    'invalid_tags': '22023',
    'invalid_hints': '22023',
    'invalid_ai_checks': '22023',
    'kind_mismatch': '22023',
    'region_country_mismatch': '22023',
    'answer_incomplete': '22023',
    'invalid_status': '22023',
    'invalid_upload': '22023',
    'image_not_found': 'P0002',
    'upload_invalid': 'P0002',
    'stale_image': '55000',
    'image_locked': '55000',
    'image_in_daily': '55000',
    'image_archived': '55000',
    'not_publishable': '55000',
    'too_many_uploads': '55000',
    'duplicate_image': '55000',
    // A8.5: draft delete. `image_not_deletable` / `image_in_use` normally
    // arrive per image inside the result; `invalid_ids` is raised. (The
    // cleanup RPCs' `invalid_keys` is only ever sent by the Edge Function.)
    'invalid_ids': '22023',
    'image_not_deletable': '55000',
    'image_in_use': '55000',
  };

  /// Maps a PostgREST error (SQLSTATE [sqlState] + constant [message]).
  factory GameError.fromPostgrest(String? sqlState, String? message) {
    final known = _byCode[message];
    if (known != null) return known();
    final adminState = adminImageCodes[message];
    if (adminState != null) return AdminImageError(message!, adminState);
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

/// An A8.3 admin image authoring refusal: a field rule ([code] names it,
/// e.g. `invalid_license`), a locked / stale / archived image, a publish
/// rule, or an upload problem. See [GameError.adminImageCodes]. Also
/// `constraint_violation` (23514) when a table rule refused an admin write.
class AdminImageError extends GameError {
  const AdminImageError(super.code, String sqlState)
    : super(sqlState: sqlState);

  /// An admin write hit a table / deferred rule (race, e.g. a daily set was
  /// built at the same moment).
  static const constraintViolation = AdminImageError(
    'constraint_violation',
    '23514',
  );
}

/// The display name broke the rules (trim, 2-30 characters, no control
/// characters); checked on the client first, the database is the last word.
class InvalidDisplayName extends GameError {
  const InvalidDisplayName() : super('invalid_display_name', sqlState: '23514');
}

/// The nickname breaks the format rules: 3-20 characters, letters (Turkish
/// included), digits, space _ . -, at least one letter (A11.0a).
class NicknameInvalid extends GameError {
  const NicknameInvalid() : super('nickname_invalid', sqlState: '22023');
}

/// The nickname is reserved or not allowed. The server never says which word
/// (A11.0a).
class NicknameReserved extends GameError {
  const NicknameReserved() : super('nickname_reserved', sqlState: '22023');
}

/// Another account already uses this nickname (case and Turkish letters
/// folded, A11.0a).
class NicknameTaken extends GameError {
  const NicknameTaken() : super('nickname_taken', sqlState: '55000');
}

/// Three nickname changes in the last 30 days already (A11.0a).
class NicknameRateLimited extends GameError {
  const NicknameRateLimited()
    : super('nickname_rate_limited', sqlState: '55000');
}

/// Too many availability checks in a short time (A11.0a).
class NicknameCheckLimited extends GameError {
  const NicknameCheckLimited()
    : super('nickname_check_limited', sqlState: '55000');
}

/// The avatar number is not 1-12 (A11.0a).
class AvatarInvalid extends GameError {
  const AvatarInvalid() : super('avatar_invalid', sqlState: '22023');
}

// Room mode (A13.1 - A13.3).

/// No such room, or the caller is not (any more) in it: the server gives the
/// same answer.
class RoomNotFound extends GameError {
  const RoomNotFound() : super('room_not_found', sqlState: 'P0002');
}

/// The player to remove has left already.
class PlayerNotFound extends GameError {
  const PlayerNotFound() : super('player_not_found', sqlState: 'P0002');
}

/// Only the owner may do this.
class NotRoomOwner extends GameError {
  const NotRoomOwner() : super('not_room_owner', sqlState: '55000');
}

/// A lobby action while a game is on.
class RoomNotInLobby extends GameError {
  const RoomNotInLobby() : super('room_not_in_lobby', sqlState: '55000');
}

/// The room is closed for good.
class RoomIsClosed extends GameError {
  const RoomIsClosed() : super('room_closed', sqlState: '55000');
}

/// A member with an account keeps the profile name and avatar.
class NotGuest extends GameError {
  const NotGuest() : super('not_guest', sqlState: '55000');
}

/// The owner tried to remove themselves.
class CannotKickSelf extends GameError {
  const CannotKickSelf() : super('cannot_kick_self', sqlState: '55000');
}

/// Ten rooms in one hour already.
class RoomCreateLimited extends GameError {
  const RoomCreateLimited() : super('room_create_limited', sqlState: '55000');
}

/// No free room code was found.
class RoomUnavailable extends GameError {
  const RoomUnavailable() : super('room_unavailable', sqlState: '55000');
}

/// Starting needs two connected players.
class NotEnoughPlayers extends GameError {
  const NotEnoughPlayers() : super('not_enough_players', sqlState: '55000');
}

/// A game would outlive the 6 hours of the room.
class RoomExpiring extends GameError {
  const RoomExpiring() : super('room_expiring', sqlState: '55000');
}

/// The result can be skipped only after 5 seconds.
class TooEarly extends GameError {
  const TooEarly() : super('too_early', sqlState: '55000');
}

/// `set_room_ready` without a value.
class InvalidReady extends GameError {
  const InvalidReady() : super('invalid_ready', sqlState: '22023');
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
