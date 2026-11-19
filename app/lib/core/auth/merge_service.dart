import '../api/game_api.dart';
import '../api/game_error.dart';
import 'auth_gateway.dart';
import 'login_intent_storage.dart';
import 'merge_ticket_storage.dart';

/// What happened to a stored ticket after signing in (A7.2).
sealed class MergeOutcome {
  const MergeOutcome();
}

/// No ticket was waiting (or it was dropped on purpose): nothing to say.
class MergeNone extends MergeOutcome {
  const MergeNone();
}

class MergeMoved extends MergeOutcome {
  const MergeMoved({required this.movedGames, required this.skippedDaily});

  final int movedGames;

  /// A daily game stayed behind because the account had played that day.
  final bool skippedDaily;
}

/// The ticket could not be used (invalid, expired, network...).
class MergeFailed extends MergeOutcome {
  const MergeFailed();
}

/// Guest -> existing account game transfer, client side (A7.2). The server
/// decides everything; this class only obtains a ticket while the guest
/// session is still active and presents it after sign-in.
class MergeService {
  MergeService({
    required this._gateway,
    required this._api,
    required this._storage,
    required this._clock,
  });

  final AuthGateway _gateway;
  final GameApi _api;
  final MergeTicketStorage _storage;
  final DateTime Function() _clock;

  /// Call while still a guest, right before moving to an existing account.
  /// Does nothing for a guest who never played. Every failure is swallowed:
  /// signing in must never depend on the transfer.
  Future<void> prepareTicket() async {
    try {
      if (!_gateway.isAnonymous) return;
      if (await _api.countOwnGames() == 0) return;
      final token = await _api.createMergeTicket();
      await _storage.save(MergeTicket(token: token, createdAt: _clock()));
    } on Object {
      // No ticket, no transfer; the sign-in goes on.
    }
  }

  /// Call after the session belongs to the account. The stored ticket is
  /// removed in every case. A guest-to-permanent conversion of the SAME user
  /// ([intent] link) never claims.
  Future<MergeOutcome> claimStored(LoginIntent intent) async {
    final ticket = await _storage.take(_clock());
    if (ticket == null) return const MergeNone();
    if (intent == LoginIntent.link) return const MergeNone();
    try {
      final result = await _api.claimMergeTicket(ticket.token);
      return MergeMoved(
        movedGames: result.movedGames,
        skippedDaily: result.skippedDailyDates.isNotEmpty,
      );
    } on TicketInvalid {
      return const MergeFailed();
    } on Object {
      return const MergeFailed();
    }
  }

  /// A new session replaces the old one: its ticket must not outlive it.
  Future<void> discard() => _storage.clear();
}
