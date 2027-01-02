import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/game_error.dart';
import '../../core/api/models/guess_models.dart';
import '../../core/api/room_api.dart';
import '../../core/auth/auth_gateway.dart';
import '../../core/map/geo_point.dart';
import '../../core/providers.dart';
import '../guess/guess_providers.dart';
import '../guess/guess_state.dart' show GuessState;
import 'room_bell.dart';
import 'room_clock.dart';
import 'room_providers.dart';
import 'room_schedule.dart';
import 'room_state.dart';

/// One room by its code. Lives as long as a page watches it; closing the page
/// is not leaving the room.
final roomControllerProvider = NotifierProvider.autoDispose
    .family<RoomController, RoomState, String>(RoomController.new);

/// A guess on its way to the server, sent again until it is settled.
class _Outgoing {
  _Outgoing(this.roomId, this.gameNo, this.round, this.guess);

  final String roomId;
  final int gameNo;
  final int round;

  /// Null = the empty "time is up" notice.
  final GuessEcho? guess;
  int failures = 0;

  /// Elapsed time of the next try.
  Duration nextTry = Duration.zero;
}

/// Follows a room: `get_room_state` is the only source of truth, everything
/// here only decides WHEN to ask and what to send.
///
/// A single repeating tick drives polls, repeats, time limits and the shown
/// seconds, so nothing is left running once it stops. Three lanes do not
/// wait for each other: reading (one at a time), the guess, the actions.
class RoomController extends Notifier<RoomState> {
  RoomController(this.code);

  final String code;

  late RoomApi _api;
  late AuthGateway _auth;
  late Duration Function() _elapsed;
  late RoomClock _clock;
  void Function()? _stopTick;
  StreamSubscription<RoomBellEvent>? _bell;

  /// Grows with every new start; answers of an older one are ignored.
  int _run = 0;
  String? _userId;
  bool _opening = false;
  bool _leaveCurrent = false;
  bool _waiting = false;

  /// Elapsed time when a refused code may be tried again.
  Duration? _retryAllowedAt;

  // Reading.
  int _readNo = 0;
  int? _reading;
  bool _readAgain = false;
  Duration _lastRead = Duration.zero;

  /// Failed reads in a row, and the step of the pause before the next one.
  int _failures = 0;
  int _backOff = 0;
  int _brokenAnswers = 0;
  Duration _nextTry = Duration.zero;
  bool _bellUp = false;

  /// Only the real bell wants to know the channel and the version.
  KeyedRoomBell? _keyedBell;
  String? _bellTopic;
  DateTime? _bellTopicAt;

  /// Seats that let a round go by, and which round that was.
  (int, int, Set<int>)? _missed;

  // The room.
  RoomSnapshot? _snapshot;
  DateTime? _snapshotAt;
  List<int> _connected = const [];
  ({String phase, int seconds})? _shown;

  // Own guess.
  (int, int)? _round;
  int _year = GuessState.defaultYear;
  GeoPoint? _pin;
  GuessProgress _guess = const NotSent();
  bool _timeUpHandled = false;
  _Outgoing? _outgoing;

  // Actions.
  int _actionNo = 0;
  RoomAction? _busy;
  Duration _busySince = Duration.zero;
  GameError? _actionError;

  @override
  RoomState build() {
    _api = ref.read(roomApiProvider);
    _auth = ref.read(authGatewayProvider);
    _elapsed = ref.read(roomElapsedProvider);
    ref.listen(authSnapshotProvider, (_, next) {
      if (next is AsyncData<AuthSnapshot?>) _checkUser(next.value?.userId);
    });
    final stopWake = ref.read(roomWakeProvider)(_onWake);
    ref.onDispose(() {
      stopWake();
      _stop();
    });
    scheduleMicrotask(_open);
    return const RoomConnecting();
  }

  // ---------------------------------------------------------------- Actions

  /// Starts over (after a refusal, an end or a failure); in the room it only
  /// asks again at once.
  void retry() {
    if (state is RoomActive) {
      _wakeUp();
    } else {
      unawaited(_open());
    }
  }

  /// "Leave the other room and enter this one."
  void joinLeavingOther() {
    if (state case RoomRefused(reason: RoomRefusal.inOtherRoom)) {
      unawaited(_open(leaveCurrent: true));
    }
  }

  void setYear(int year) {
    if (!_canEditGuess) return;
    _year = year;
    _publish();
  }

  void setPin(GeoPoint? pin) {
    if (!_canEditGuess) return;
    _pin = pin;
    _publish();
  }

  /// Sends year and pin; both are locked from here.
  void submitGuess() {
    final pin = _pin;
    final now = _clock.now;
    final phase = _snapshot?.phase;
    if (!_canEditGuess || pin == null || now == null) return;
    if (phase is! PlayingPhase ||
        !now.isBefore(phase.deadlineAt.add(RoomTimes.guessGrace))) {
      return;
    }
    _sendGuess(phase, GuessEcho(year: _year, point: pin));
    _publish();
  }

  Future<void> setReady(bool ready) =>
      _act(RoomAction.ready, (id) => _api.setReady(id, ready: ready));

  Future<void> updateSettings(RoomSettings settings) =>
      _act(RoomAction.settings, (id) => _api.updateSettings(id, settings));

  Future<void> setIdentity({String? displayName, int? avatarId}) => _act(
    RoomAction.identity,
    (id) => _api.setIdentity(id, displayName: displayName, avatarId: avatarId),
  );

  Future<void> kick({required int seat, required int joinNo}) => _act(
    RoomAction.kick,
    (id) => _api.kickPlayer(id, seat: seat, joinNo: joinNo),
  );

  Future<void> start() => _act(RoomAction.start, _api.startRoom);

  /// The owner ends the shown result screen.
  Future<void> skipResult() async {
    final phase = _snapshot?.phase;
    if (phase is! ResultPhase) return;
    await _act(
      RoomAction.skipResult,
      (id) => _api.skipResult(id, phase.roundNumber),
    );
  }

  /// The owner takes everybody back to the lobby.
  Future<void> playAgain() => _act(RoomAction.playAgain, _api.reopenRoom);

  Future<void> leave() => _act(RoomAction.leave, (id) async {
    await _api.leaveRoom(id);
    return null;
  });

  void clearError() {
    _actionError = null;
    _publish();
  }

  // ------------------------------------------------------- Start and finish

  Future<void> _open({bool leaveCurrent = false}) async {
    if (!ref.mounted) return;
    final run = ++_run;
    _stop();
    _clock = RoomClock(_elapsed);
    _leaveCurrent = leaveCurrent;
    _waiting = false;
    _retryAllowedAt = null;
    _reading = null;
    _readAgain = false;
    _failures = _backOff = _brokenAnswers = 0;
    _bellUp = false;
    _bellTopic = null;
    _bellTopicAt = null;
    _missed = null;
    _snapshot = null;
    _snapshotAt = null;
    _connected = const [];
    _shown = null;
    _round = null;
    _outgoing = null;
    _busy = null;
    _actionError = null;
    _opening = true;
    state = const RoomConnecting();
    try {
      final session = ref.read(sessionProvider);
      if (!session.isLoading &&
          (session.hasError || _auth.currentUserId == null)) {
        ref.invalidate(sessionProvider);
      }
      await ref.read(sessionProvider.future);
    } on Object catch (e) {
      if (ref.mounted && run == _run) _fail(GameError.fromException(e));
      return;
    }
    if (!ref.mounted || run != _run) return;
    _userId = _auth.currentUserId;
    _opening = false;
    _stopTick = ref.read(tickSchedulerProvider)(_tick);
    unawaited(_read());
  }

  /// Nothing runs and nothing is sent after this.
  void _stop() {
    _stopTick?.call();
    _stopTick = null;
    unawaited(_bell?.cancel());
    _bell = null;
    _keyedBell = null;
  }

  void _finish(RoomState last) {
    _run++;
    _stop();
    _snapshot = null;
    _outgoing = null;
    state = last;
  }

  void _end(RoomEnd reason) => _finish(RoomEnded(reason));

  void _fail(GameError error) => _finish(RoomFailed(error));

  bool get _running => _stopTick != null;

  /// False (and over) when somebody else, or nobody, is signed in now. The
  /// same guest turning into an account keeps the id and stays.
  bool _checkUser(String? userId) {
    if (!_running || userId == _userId) return _running;
    _end(userId == null ? RoomEnd.signedOut : RoomEnd.accountChanged);
    return false;
  }

  // ------------------------------------------------------------------- Time

  void _tick() {
    if (!_running || !_checkUser(_auth.currentUserId)) return;
    final elapsed = _elapsed();
    if (_reading != null && elapsed - _lastRead >= RoomTimes.readTimeout) {
      _reading = null;
      _readFailed(const NetworkError());
      if (!_running) return;
    }
    if (_busy != null && elapsed - _busySince >= RoomTimes.actionTimeout) {
      _actionFailed(const NetworkError());
    }
    _tellBell();
    _timeUp();
    _repeatGuess();
    if (_reading == null && _isReadDue(elapsed)) unawaited(_read());
    _publish();
  }

  bool _isReadDue(Duration elapsed) {
    if (_opening || state is RoomRefused) return false;
    if (_failures > 0) return elapsed >= _nextTry;
    if (_waiting) return elapsed - _lastRead >= RoomTimes.waitingPoll;
    final snapshot = _snapshot;
    final last = _clock.at(_lastRead);
    final now = _clock.now;
    if (snapshot == null || last == null || now == null) return true;
    return !now.isBefore(
      nextRoomRead(
        snapshot.phase,
        last,
        bellConnected: _bellUp && !_mayCloseEarly(snapshot.phase),
      ),
    );
  }

  bool _mayCloseEarly(RoomPhase phase) {
    if (phase is! PlayingPhase) return false;
    final seats = switch (_missed) {
      (final game, final round, final seats)
          when game == phase.gameNo && round == phase.roundNumber - 1 =>
        seats,
      _ => null,
    };
    return mayCloseEarly(phase, seats);
  }

  /// The tab is in front again (or the player asks): a request from before
  /// may never be answered, so it is not waited for.
  void _onWake() {
    if (!_running || state is RoomRefused) return;
    if (!_checkUser(_auth.currentUserId)) return;
    _wakeUp();
  }

  void _wakeUp() {
    if (_reading != null && _elapsed() - _lastRead >= RoomTimes.poll) {
      _reading = null;
    }
    _backOff = 0;
    _askNow();
  }

  // ---------------------------------------------------------------- Reading

  /// Reads now, or right after the read that is running.
  void _askNow() {
    if (!_running) return;
    if (_reading != null) {
      _readAgain = true;
    } else {
      unawaited(_read());
    }
  }

  Future<void> _read() async {
    final run = _run;
    final token = ++_readNo;
    final sent = _elapsed();
    _reading = token;
    _readAgain = false;
    _lastRead = sent;
    final known = _snapshot;
    try {
      if (known == null) {
        final reply = await _api.joinRoom(code, leaveCurrent: _leaveCurrent);
        if (!ref.mounted || run != _run) return;
        // A lost request that answers late may still bring the room.
        if (_reading != token && reply is! JoinEntered) return;
        _onJoined(reply, sent);
        // Entering does not tell the channel; the next read does.
        if (_keyedBell != null) _readAgain = true;
      } else {
        final reply = await _api.getRoomState(
          known.roomId,
          knownVersion: known.version,
          withBell: _keyedBell != null,
        );
        if (!ref.mounted || run != _run) return;
        _onReply(reply, sent);
      }
      if (run != _run) return;
      _failures = _backOff = _brokenAnswers = 0;
    } on Object catch (e) {
      if (!ref.mounted || run != _run || _reading != token) return;
      _reading = null;
      _readFailed(GameError.fromException(e));
      if (_running) _publish();
      return;
    }
    if (_reading == token) _reading = null;
    _publish();
    if (_readAgain && _reading == null) unawaited(_read());
  }

  void _onJoined(JoinReply reply, Duration sent) {
    switch (reply) {
      case JoinEntered(:final snapshot):
        _onSnapshot(snapshot, sent);
      case JoinInProgress():
        _waiting = true;
      case JoinNotFound():
        _refuse(RoomRefusal.notFound);
      case JoinFull():
        _refuse(RoomRefusal.full);
      case JoinKicked():
        _refuse(RoomRefusal.kicked);
      case JoinTooManyAttempts(:final retryAfter):
        _retryAllowedAt = _elapsed() + retryAfter;
        _refuse(RoomRefusal.tooManyAttempts);
      case JoinInOtherRoom(:final code, :final phase):
        _refuse(RoomRefusal.inOtherRoom, code: code, phase: phase);
    }
  }

  void _refuse(RoomRefusal reason, {String? code, RoomPhaseName? phase}) {
    state = RoomRefused(
      reason,
      wasWaiting: _waiting,
      retryIn: _retrySeconds,
      otherCode: code,
      otherPhase: phase,
    );
    // Only the "try again in N s" screen still needs the tick.
    if (reason != RoomRefusal.tooManyAttempts) _finish(state);
  }

  int? get _retrySeconds {
    final at = _retryAllowedAt;
    if (at == null) return null;
    final left = _ceilSeconds(at - _elapsed());
    return left > 0 ? left : null;
  }

  void _onReply(RoomReply reply, Duration sent) {
    switch (reply) {
      case RoomKicked():
        _end(RoomEnd.kicked);
      case RoomClosed():
        _end(RoomEnd.closed);
      case RoomSnapshot():
        _onSnapshot(reply, sent);
      case RoomUnchanged(:final version, :final serverNow, :final connected):
        _clock.add(sent: sent, received: _elapsed(), serverNow: serverNow);
        if (version == _snapshot?.version && serverNow.isAfter(_snapshotAt!)) {
          _snapshotAt = serverNow;
          _connected = connected;
        }
    }
    if (reply case RoomBellInfo(:final bell, :final serverNow)
        when _keyedBell != null) {
      // A late answer may still name the channel from before.
      if (_bellTopicAt?.isAfter(serverNow) ?? false) return;
      _bellTopicAt = serverNow;
      _bellTopic = bell;
      _tellBell();
    }
  }

  void _tellBell() {
    final room = _snapshot;
    if (room == null) return;
    _keyedBell?.update(room.roomId, topic: _bellTopic, version: room.version);
  }

  /// Takes the state unless a newer one is already here.
  void _onSnapshot(RoomSnapshot next, Duration sent) {
    _clock.add(sent: sent, received: _elapsed(), serverNow: next.serverNow);
    final current = _snapshot;
    if (current != null &&
        (next.version < current.version ||
            next.version == current.version &&
                !next.serverNow.isAfter(_snapshotAt!))) {
      return;
    }
    _snapshot = next;
    _snapshotAt = next.serverNow;
    _connected = next.connected;
    _waiting = false;
    _leaveCurrent = false;
    if (next.phase case ResultPhase(
      :final gameNo,
      :final roundNumber,
      :final results,
    )) {
      _missed = (
        gameNo,
        roundNumber,
        {
          for (final r in results)
            if (r.timedOut) r.seat,
        },
      );
    }
    _syncGuess(next.phase);
    if (current == null) {
      final bell = ref.read(roomBellProvider);
      if (bell is KeyedRoomBell) _keyedBell = bell;
      _bell = bell
          .listen(next.roomId)
          .listen(
            _onBell,
            onError: (Object _) => _bellUp = false,
            onDone: () => _bellUp = false,
          );
    }
  }

  void _onBell(RoomBellEvent event) {
    if (event != RoomBellEvent.ring) _bellUp = event == RoomBellEvent.up;
    _askNow();
  }

  void _readFailed(GameError error) {
    switch (error) {
      case RoomNotFound() when _snapshot != null:
        return _end(RoomEnd.leftElsewhere);
      case RoomIsClosed():
        return _end(RoomEnd.closed);
      // Offline the token cannot be renewed, which looks the same as being
      // signed out; the id tells them apart.
      case NotAuthenticated() when !_checkUser(_auth.currentUserId):
        return;
      case ParseError():
      case UnknownGameError() when _snapshot == null:
        if (++_brokenAnswers >= 3) return _fail(error);
      default:
        break;
    }
    _nextTry = _elapsed() + RoomTimes.backOff[_backOff];
    if (_backOff < RoomTimes.backOff.length - 1) _backOff++;
    _failures++;
  }

  // -------------------------------------------------------------- Own guess

  bool get _canEditGuess =>
      _running && _snapshot?.phase is PlayingPhase && _guess is NotSent;

  /// A new round starts empty; what the server already has wins.
  void _syncGuess(RoomPhase phase) {
    if (phase is! PlayingPhase) {
      _outgoing = null;
      _round = null;
      _pin = null;
      return;
    }
    final round = (phase.gameNo, phase.roundNumber);
    if (round != _round) {
      _round = round;
      _year = GuessState.defaultYear;
      _pin = null;
      _guess = const NotSent();
      _timeUpHandled = false;
      _outgoing = null;
    }
    final mine = phase.mySubmission;
    if (mine == null) return;
    _outgoing = null;
    _timeUpHandled = true;
    final guess = mine.guess;
    if (guess == null) {
      _guess = const TimeUp();
    } else {
      _year = guess.year;
      _pin = guess.point;
      _guess = Sent(guess);
    }
  }

  /// At the deadline: the pin goes out by itself; without one the server gets
  /// the empty notice, so the others do not wait for the tolerance.
  void _timeUp() {
    final phase = _snapshot?.phase;
    final now = _clock.now;
    if (phase is! PlayingPhase || now == null) return;
    if (_timeUpHandled || _guess is! NotSent) return;
    final pin = _pin;
    if (pin != null) {
      if (now.isBefore(phase.deadlineAt)) return;
      _timeUpHandled = true;
      _sendGuess(phase, GuessEcho(year: _year, point: pin));
    } else {
      if (now.isBefore(phase.deadlineAt.add(RoomTimes.emptyGuessDelay))) return;
      _timeUpHandled = true;
      _guess = const TimeUp();
      _sendGuess(phase, null);
    }
  }

  void _sendGuess(PlayingPhase phase, GuessEcho? guess) {
    final out = _Outgoing(
      _snapshot!.roomId,
      phase.gameNo,
      phase.roundNumber,
      guess,
    );
    _outgoing = out;
    if (guess != null) _guess = Sending(guess);
    _actionError = null;
    unawaited(_tryGuess(out));
  }

  /// Sends the same guess again when it is time. Harmless: the server keeps
  /// the first one. Over when the round cannot take a guess any more.
  void _repeatGuess() {
    final out = _outgoing;
    final phase = _snapshot?.phase;
    if (out == null || phase is! PlayingPhase || _elapsed() < out.nextTry) {
      return;
    }
    if (_clock.now!.isAfter(phase.deadlineAt.add(RoomTimes.guessGrace))) return;
    final guess = out.guess;
    if (guess != null) _guess = Sending(guess, retrying: true);
    unawaited(_tryGuess(out));
  }

  Future<void> _tryGuess(_Outgoing out) async {
    final run = _run;
    final phase = _snapshot!.phase as PlayingPhase;
    final nearEnd = !_clock.now!.isBefore(
      phase.deadlineAt.subtract(const Duration(seconds: 1)),
    );
    out.nextTry =
        _elapsed() +
        (nearEnd ? RoomTimes.guessUnansweredAtEnd : RoomTimes.guessUnanswered);
    GameError? error;
    try {
      await _api.submitGuess(out.roomId, out.round, out.guess);
    } on Object catch (e) {
      error = GameError.fromException(e);
    }
    // Settled already (another try, the state, a new round).
    if (!ref.mounted || run != _run || !identical(_outgoing, out)) return;
    switch (error) {
      case null || RoundAlreadyGuessed():
        _outgoing = null;
        final guess = out.guess;
        _guess = guess == null ? const TimeUp() : Sent(guess);
        _askNow();
      // Too late, or an earlier try closed the round: the state tells.
      case RoundClosed() || RoomIsClosed() || RoomNotFound():
        _outgoing = null;
        _askNow();
      case GuessIncomplete():
        // The empty notice came a moment too early: once more, then the
        // server closes the round on its own.
        if (out.failures++ == 0) {
          out.nextTry = _elapsed() + RoomTimes.guessRetry.first;
        } else {
          _outgoing = null;
        }
      case InvalidYear() || InvalidLatitude() || InvalidLongitude():
        _outgoing = null;
        _guess = const NotSent();
        _actionError = error;
      default:
        const waits = RoomTimes.guessRetry;
        out.nextTry =
            _elapsed() +
            waits[out.failures < waits.length
                ? out.failures
                : waits.length - 1];
        out.failures++;
        final guess = out.guess;
        if (guess != null) _guess = Sending(guess, retrying: true);
    }
    _publish();
  }

  // ---------------------------------------------------------------- Actions

  /// One action at a time. [call] returns the new state, or null for leaving.
  Future<void> _act(
    RoomAction action,
    Future<RoomSnapshot?> Function(String roomId) call,
  ) async {
    final snapshot = _snapshot;
    if (!_running || snapshot == null || _busy != null) return;
    final run = _run;
    final token = ++_actionNo;
    final sent = _elapsed();
    _busy = action;
    _busySince = sent;
    _actionError = null;
    _publish();
    try {
      final next = await call(snapshot.roomId);
      if (!ref.mounted || run != _run) return;
      if (next == null) return _end(RoomEnd.left);
      _onSnapshot(next, sent);
      // As good as a read: the next one is a full pause away.
      if (sent > _lastRead && _reading == null) _lastRead = sent;
      if (token == _actionNo) {
        _busy = null;
        _actionError = null; // it was only slow
      }
    } on Object catch (e) {
      if (!ref.mounted || run != _run || token != _actionNo) return;
      if (_busy == null) return;
      final error = GameError.fromException(e);
      if (action == RoomAction.leave && error is RoomNotFound) {
        return _end(RoomEnd.left);
      }
      _actionFailed(error);
    }
    _publish();
  }

  /// The room may look different from what the player saw: read it again.
  void _actionFailed(GameError error) {
    _busy = null;
    _actionError = error;
    _askNow();
  }

  // ------------------------------------------------------------------ State

  static int _ceilSeconds(Duration d) =>
      (d.inMicroseconds / Duration.microsecondsPerSecond).ceil();

  /// Whole seconds until the phase ends. Within one phase it does not go up,
  /// unless the clock was really wrong (more than 2 s).
  int? _secondsLeft(RoomSnapshot room, DateTime now) {
    final phase = room.phase;
    final (id, end) = switch (phase) {
      LobbyPhase() => ('', null),
      CountdownPhase(:final gameNo, :final startsAt) => ('c$gameNo', startsAt),
      PlayingPhase(:final gameNo, :final roundNumber, :final deadlineAt) => (
        'p$gameNo.$roundNumber',
        deadlineAt,
      ),
      ResultPhase(:final gameNo, :final roundNumber, :final endsAt) => (
        'r$gameNo.$roundNumber',
        endsAt,
      ),
      FinishedPhase(:final gameNo, :final endsAt) => ('f$gameNo', endsAt),
    };
    if (end == null) return null;
    var seconds = _ceilSeconds(end.difference(now));
    if (seconds < 0) seconds = 0;
    final limit = room.settings.roundTimeLimitSeconds;
    if (phase is PlayingPhase && seconds > limit) seconds = limit;
    final shown = _shown;
    if (shown != null &&
        shown.phase == id &&
        seconds > shown.seconds &&
        seconds - shown.seconds <= 2) {
      seconds = shown.seconds;
    }
    _shown = (phase: id, seconds: seconds);
    return seconds;
  }

  void _publish() {
    if (!_running) return;
    final reconnecting = _failures >= 2;
    final room = _snapshot;
    final now = _clock.now;
    if (state case final RoomRefused refused) {
      state = RoomRefused(
        refused.reason,
        wasWaiting: refused.wasWaiting,
        retryIn: _retrySeconds,
      );
      return;
    }
    if (room == null || now == null) {
      state = _waiting
          ? RoomWaiting(reconnecting: reconnecting)
          : RoomConnecting(reconnecting: reconnecting);
      return;
    }
    final phase = room.phase;
    state = RoomActive(
      roomId: room.roomId,
      code: room.code,
      kind: room.kind,
      maxPlayers: room.maxPlayers,
      settings: room.settings,
      mySeat: room.mySeat,
      ownerSeat: room.ownerSeat,
      players: [
        for (final p in room.players)
          RoomPlayer(
            seat: p.seat,
            joinNo: p.joinNo,
            name: p.displayName,
            avatarId: p.avatarId,
            isGuest: p.isGuest,
            ready: p.ready,
            connected: _connected.contains(p.seat),
            isMe: p.seat == room.mySeat,
            isOwner: p.seat == room.ownerSeat,
          ),
      ],
      phase: phase,
      secondsLeft: _secondsLeft(room, now),
      canSkip:
          phase is ResultPhase &&
          room.ownerSeat == room.mySeat &&
          !now.isBefore(phase.skipFrom),
      draft: phase is PlayingPhase
          ? RoomDraft(year: _year, pin: _pin, guess: _guess)
          : null,
      link: reconnecting ? RoomLink.reconnecting : RoomLink.online,
      busy: _busy,
      actionError: _actionError,
    );
  }
}
