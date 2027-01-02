import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:histoguessr/core/api/supabase_room_api.dart';
import 'package:histoguessr/core/providers.dart';
import 'package:histoguessr/features/guess/guess_providers.dart';
import 'package:histoguessr/features/room/realtime_room_bell.dart';
import 'package:histoguessr/features/room/room_bell.dart';
import 'package:histoguessr/features/room/room_controller.dart';
import 'package:histoguessr/features/room/room_providers.dart';
import 'package:histoguessr/features/room/room_state.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'fake_auth_gateway.dart';
import 'fake_room_channels.dart';

Duration ms(int n) => Duration(milliseconds: n);
Duration sec(num n) => Duration(milliseconds: (n * 1000).round());

/// Time for the room tests: nothing happens except in [run].
class RoomWorld {
  RoomWorld() {
    server = FakeRoomServer(() => serverStart.add(now), after: after);
  }

  static final serverStart = DateTime.utc(2027, 1, 1, 12);

  Duration now = Duration.zero;
  final _events = <(Duration, int, void Function())>[];
  int _no = 0;
  late final FakeRoomServer server;
  final List<RoomClient> clients = [];

  /// Repeating ticks that are still running.
  int ticking = 0;

  void after(Duration wait, void Function() action) =>
      _events.add((now + wait, _no++, action));

  Future<void> run(Duration time) async {
    final end = now + time;
    await _settle();
    while (true) {
      (Duration, int, void Function())? next;
      for (final e in _events) {
        if (e.$1 > end) continue;
        if (next == null ||
            e.$1 < next.$1 ||
            e.$1 == next.$1 && e.$2 < next.$2) {
          next = e;
        }
      }
      if (next == null) break;
      _events.remove(next);
      now = next.$1;
      next.$3();
      await _settle();
    }
    now = end;
  }

  /// Lets answers arrive; widget tests pump a frame instead (their clock is
  /// not the real one).
  Future<void> Function() settle = () => Future<void>.delayed(Duration.zero);

  Future<void> _settle() => settle();

  /// Runs until [done], in small steps.
  Future<void> until(bool Function() done, {Duration max = _minute}) async {
    final end = now + max;
    while (!done()) {
      if (now >= end) throw StateError('did not happen within $max');
      await run(ms(50));
    }
  }

  static const _minute = Duration(minutes: 2);

  /// [page]: the test shows a real page and sets [RoomClient.container] to
  /// its container; without it the client runs its controller alone.
  RoomClient open(
    String user, {
    String? code,
    FakeAuthGateway? auth,
    bool page = false,
    bool realBell = false,
  }) {
    final client = RoomClient(
      this,
      user,
      code ?? server.code,
      auth: auth,
      page: page,
      realBell: realBell,
    );
    clients.add(client);
    return client;
  }

  void Function() _tick(void Function() onTick) {
    var on = true;
    ticking++;
    void again() {
      if (!on) return;
      onTick();
      after(ms(250), again);
    }

    after(ms(250), again);
    return () {
      if (on) ticking--;
      on = false;
    };
  }
}

/// One browser tab: a real controller and a real [SupabaseRoomApi] on top of a
/// connection that can be slow, lose things or be gone.
class RoomClient {
  RoomClient(
    this.world,
    this.user,
    String code, {
    FakeAuthGateway? auth,
    bool page = false,
    this.realBell = false,
  }) : auth = auth ?? FakeAuthGateway(userId: user) {
    provider = roomControllerProvider(code);
    if (page) return;
    container = ProviderContainer(overrides: overrides);
    container.listen(provider, (_, next) {
      history.add(next);
    }, fireImmediately: true);
  }

  late final List<Override> overrides = [
    roomApiProvider.overrideWithValue(SupabaseRoomApi(_rpc)),
    authGatewayProvider.overrideWithValue(auth),
    roomElapsedProvider.overrideWithValue(() => world.now - slept),
    clockProvider.overrideWithValue(
      () => throw StateError('the device clock must not be used'),
    ),
    tickSchedulerProvider.overrideWithValue(world._tick),
    roomWakeProvider.overrideWithValue((onWake) {
      wake = onWake;
      return () => wake = null;
    }),
    roomBellProvider.overrideWithValue(
      realBell ? RealtimeRoomBell(channels, () => world.now - slept) : bell,
    ),
  ];

  final RoomWorld world;
  final String user;
  final FakeAuthGateway auth;
  late final NotifierProvider<RoomController, RoomState> provider;
  late final ProviderContainer container;
  final FakeBell bell = FakeBell();

  /// The real bell on top of fake channels, instead of [bell].
  final bool realBell;
  late final FakeRoomChannels channels = FakeRoomChannels(world, user);
  final List<RoomState> history = [];

  /// Server functions called, with the time.
  final List<(String, Duration)> calls = [];
  void Function()? wake;

  // The connection.
  Duration up = ms(40);
  Duration down = ms(40);
  bool offline = false;

  /// Requests that vanish without any answer (functions by name).
  final Set<String> swallow = {};

  /// Requests that arrive but whose answer is lost (functions by name).
  final Set<String> loseReply = {};

  /// Extra time for the next answer of a function.
  final Map<String, Duration> slowReply = {};

  /// Time the computer slept (its timer stood still).
  Duration slept = Duration.zero;

  /// Open requests right now, and the most there ever were.
  final Map<String, int> open = {}, mostOpen = {};

  RoomController get room => container.read(provider.notifier);
  RoomState get state => container.read(provider);
  RoomActive get active => state as RoomActive;

  int count(String function) => calls.where((c) => c.$1 == function).length;

  void close() => container.dispose();

  Future<dynamic> _rpc(String function, Map<String, dynamic> params) {
    calls.add((function, world.now));
    final result = Completer<dynamic>();
    final n = open[function] = (open[function] ?? 0) + 1;
    if (n > (mostOpen[function] ?? 0)) mostOpen[function] = n;
    void finish(void Function() how) {
      open[function] = open[function]! - 1;
      how();
    }

    if (offline) {
      world.after(
        ms(20),
        () => finish(() => result.completeError(TimeoutException('offline'))),
      );
      return result.future;
    }
    if (swallow.contains(function)) return result.future;
    world.after(up, () {
      Object? reply;
      sb.PostgrestException? error;
      try {
        reply = world.server.call(user, function, params);
      } on sb.PostgrestException catch (e) {
        error = e;
      }
      if (loseReply.contains(function)) return;
      world.after(down + (slowReply.remove(function) ?? Duration.zero), () {
        finish(
          () => error == null
              ? result.complete(reply)
              : result.completeError(error),
        );
      });
    });
    return result.future;
  }
}

class FakeBell implements RoomBell {
  final events = StreamController<RoomBellEvent>.broadcast();

  @override
  Stream<RoomBellEvent> listen(String roomId) => events.stream;
}

class _Player {
  _Player(
    this.user,
    this.seat,
    this.joinNo,
    this.seen, {
    String? name,
    int? avatarId,
    this.guest = true,
    this.ready = false,
  }) : name = name ?? user,
       avatarId = avatarId ?? seat;

  final String user;
  final int seat;
  final int joinNo;
  DateTime seen;
  String name;
  int avatarId;
  final bool guest;
  bool ready;

  /// kicked | closed | left | moved
  String? gone;
}

class _Guess {
  _Guess(this.year, this.lat, this.lng, this.at);

  final int? year;
  final double? lat;
  final double? lng;
  final DateTime at;
}

class _Round {
  _Round(this.number, this.startedAt, this.deadlineAt);

  final int number;
  final DateTime startedAt;
  final DateTime deadlineAt;
  DateTime? closedAt;
  final Map<_Player, _Guess> guesses = {};
}

/// Points for the year and the place, and how far off both were.
typedef FakeScore = ({int year, int place, int yearError, double km});

/// The rules of A13.1 / A13.2 as far as the client can see them. Its answers
/// are compared with the real ones in `fake_room_server_test.dart`.
class FakeRoomServer {
  FakeRoomServer(this._now, {this._after}) {
    enter('owner');
  }

  // ------------------------------------------------------------ the bell

  final void Function(Duration wait, void Function() action)? _after;

  /// Gets one call per transaction that changed the room: the channel from
  /// before it and the version after it.
  final List<void Function(String topic, int version)> onRing = [];
  bool bellOn = true;
  int _key = 1;
  bool _ringing = false;

  String get topic => 'room:${_key.toRadixString(16).padLeft(32, '0')}';

  bool mayListen(String user, String wanted) =>
      bellOn && !closed && wanted == topic && _of(user) != null;

  int _version = 1;
  int get version => _version;
  set version(int value) {
    _version = value;
    if (_ringing || onRing.isEmpty) return;
    _ringing = true;
    final before = topic;
    _after!(Duration.zero, () {
      _ringing = false;
      if (!bellOn) return;
      for (final ring in onRing) {
        ring(before, _version);
      }
    });
  }

  /// Values that must never be in the state of an open round.
  static const secretYear = 1987;
  static const secretPlace = 'Gizli Yer';
  static const secretScore = 7321;

  final DateTime Function() _now;
  final String code = 'ABC234';
  final String roomId = '11111111-2222-4333-8444-555555555555';
  String phase = 'lobby';
  DateTime? phaseEndsAt;
  int? ownerSeat;
  int limit = 60;
  List<String> eraIds = [];
  String? regionId;
  String? kind;
  int gameNo = 0;
  bool closed = false;
  int _joins = 0;
  final List<_Player> _people = [];
  List<_Player> _inGame = [];
  final List<_Round> _rounds = [];

  /// Adds answers and scores to the open round (a broken server).
  bool leaky = false;

  /// Points of a guess by user and round; null = everybody has [secretScore].
  /// The standings then follow the totals, equal totals share a place.
  FakeScore Function(String user, int round)? scoring;

  /// The round's answer row is gone.
  bool noAnswer = false;

  /// Written over the round's answer.
  Map<String, dynamic> Function(int round)? answers;

  /// Next answers that break the contract.
  int garbled = 0;

  /// Next answers for `join_room`, instead of the real one.
  final List<Map<String, dynamic>> joinAnswers = [];

  /// Raised instead of the real answer, by function.
  final Map<String, sb.PostgrestException> errors = {};

  /// Last raw answer by function.
  final Map<String, Object?> lastAnswer = {};

  /// Last parameters by function.
  final Map<String, Map<String, dynamic>> lastParams = {};

  /// Guesses that were stored: user, round, year.
  final List<(String, int, int?)> stored = [];

  // ------------------------------------------------- what other people do

  /// Name, avatar and account of somebody who comes in later, by user.
  final Map<String, ({String name, int avatarId, bool guest})> people = {};

  /// Names that belong to an account and names nobody may use.
  final Set<String> takenNames = {}, reservedNames = {};

  void enter(
    String user, {
    String? name,
    int? avatarId,
    bool? guest,
    bool ready = false,
  }) {
    final used = {for (final p in _here) p.seat};
    var seat = 1;
    while (used.contains(seat)) {
      seat++;
    }
    final known = people[user];
    _people.add(
      _Player(
        user,
        seat,
        ++_joins,
        _now(),
        name: name ?? known?.name,
        avatarId: avatarId ?? known?.avatarId,
        guest: guest ?? known?.guest ?? true,
        ready: ready,
      ),
    );
    ownerSeat ??= seat;
    version++;
  }

  void leave(String user, [String how = 'left']) {
    final p = _of(user)!;
    p.gone = how;
    version++;
    _key++;
    if (ownerSeat == p.seat) {
      ownerSeat = _here.isEmpty ? null : _here.first.seat;
    }
    if (_here.isEmpty) closed = true;
    _advance();
  }

  void close() {
    for (final p in _here.toList()) {
      p.gone = 'closed';
    }
    closed = true;
    version++;
  }

  void start() {
    gameNo++;
    _rounds.clear();
    _inGame = _here.toList();
    phase = 'countdown';
    phaseEndsAt = _now().add(sec(3));
    version++;
  }

  void guess(
    String user, {
    int? year = 1950,
    double lat = 40,
    double lng = 30,
  }) {
    _advance();
    _store(
      _of(user)!,
      year,
      year == null ? null : lat,
      year == null ? null : lng,
    );
  }

  void reopen() {
    phase = 'lobby';
    phaseEndsAt = null;
    for (final p in _here) {
      p.ready = false;
    }
    version++;
  }

  /// [user] stays connected although it has no controller.
  void seen(String user) => _of(user)!.seen = _now();

  int get round => _rounds.isEmpty ? 0 : _rounds.last.number;

  // -------------------------------------------------------------- the rules

  Iterable<_Player> get _here => _people.where((p) => p.gone == null);

  _Player? _of(String user) {
    for (final p in _here) {
      if (p.user == user) return p;
    }
    return null;
  }

  Never _raise(String state, String code) =>
      throw sb.PostgrestException(message: code, code: state);

  /// Applies every step that is due, at its written time.
  void _advance() {
    while (!closed) {
      final now = _now();
      final open = phase == 'playing' ? _rounds.last : null;
      final everybody =
          open != null &&
          _inGame.where((p) => p.gone == null).every(open.guesses.containsKey);
      if (open != null && everybody) {
        _closeRound(open, now);
        continue;
      }
      final due = phaseEndsAt;
      if (due == null || due.isAfter(now)) break;
      switch (phase) {
        case 'countdown':
          _openRound(1, due);
        case 'playing':
          _closeRound(open!, due);
        case 'result' when _rounds.length < 5:
          _openRound(_rounds.length + 1, due);
        case 'result':
          phase = 'finished';
          phaseEndsAt = due.add(const Duration(minutes: 15));
          version++;
        case 'finished':
          close();
      }
    }
  }

  void _openRound(int number, DateTime at) {
    final r = _Round(number, at, at.add(sec(3 + limit)));
    _rounds.add(r);
    phase = 'playing';
    phaseEndsAt = r.deadlineAt.add(sec(2));
    version++;
  }

  void _closeRound(_Round r, DateTime at) {
    for (final p in _inGame) {
      r.guesses.putIfAbsent(p, () => _Guess(null, null, null, at));
    }
    r.closedAt = at;
    phase = 'result';
    phaseEndsAt = at.add(sec(10));
    version++;
  }

  void _store(_Player p, int? year, double? lat, double? lng) {
    final r = phase == 'playing' ? _rounds.last : null;
    if (r == null) _raise('55000', 'round_closed');
    if (r.guesses.containsKey(p)) _raise('55000', 'round_already_guessed');
    if (year == null && _now().isBefore(r.deadlineAt)) {
      _raise('22023', 'guess_incomplete');
    }
    r.guesses[p] = _Guess(year, lat, lng, _now());
    stored.add((p.user, r.number, year));
    version++;
    _advance();
  }

  // --------------------------------------------------------------- requests

  Object? call(String user, String function, Map<String, dynamic> params) {
    lastParams[function] = params;
    final error = errors[function];
    if (error != null) throw error;
    _advance();
    final answer = function == 'join_room' && joinAnswers.isNotEmpty
        ? joinAnswers.removeAt(0)
        : _answer(user, function, params);
    if (garbled > 0) {
      garbled--;
      return {'status': 'ok', 'unchanged': false};
    }
    return lastAnswer[function] = answer;
  }

  Object? _answer(String user, String function, Map<String, dynamic> params) {
    if (function == 'join_room') return _join(user, params);
    if (function == 'create_room') return _create(user, params);
    if (params['p_room_id'] != roomId) _raise('P0002', 'room_not_found');
    final me = _of(user);
    if (function == 'get_room_state') {
      if (me == null) {
        final last = _people.where((p) => p.user == user).lastOrNull;
        if (last?.gone == 'kicked') return {'status': 'kicked'};
        if (last?.gone == 'closed') return {'status': 'closed'};
        _raise('P0002', 'room_not_found');
      }
      me.seen = _now();
      return {
        ..._state(me, params['p_known_version'] as int?),
        if (params['p_bell'] == true) 'bell': bellOn && !closed ? topic : null,
      };
    }
    if (function == 'leave_room') {
      if (me != null) leave(user);
      return {'status': 'left'};
    }
    if (closed) _raise('55000', 'room_closed');
    if (me == null) _raise('P0002', 'room_not_found');
    me.seen = _now();
    void owner() {
      if (ownerSeat != me.seat) _raise('55000', 'not_room_owner');
    }

    void lobby() {
      if (phase != 'lobby') _raise('55000', 'room_not_in_lobby');
    }

    switch (function) {
      case 'submit_room_guess':
        if (phase != 'playing' || _rounds.last.number != params['p_round']) {
          _raise('55000', 'round_closed');
        }
        _store(
          me,
          params['p_year'] as int?,
          params['p_lat'] as double?,
          params['p_lng'] as double?,
        );
        return {'accepted': true};
      case 'set_room_ready':
        lobby();
        me.ready = params['p_ready'] as bool;
        version++;
      case 'update_room_settings':
        owner();
        lobby();
        _settings(params);
        version++;
      case 'kick_room_player':
        owner();
        lobby();
        final target = _here
            .where(
              (p) =>
                  p.seat == params['p_seat'] && p.joinNo == params['p_join_no'],
            )
            .firstOrNull;
        if (target == null) _raise('P0002', 'player_not_found');
        leave(target.user, 'kicked');
      case 'start_room':
        owner();
        lobby();
        if (_here.where(_connected).length < 2) {
          _raise('55000', 'not_enough_players');
        }
        start();
      case 'skip_room_result':
        owner();
        if (phase == 'result' && _rounds.last.number == params['p_round']) {
          if (_now().isBefore(_rounds.last.closedAt!.add(sec(5)))) {
            _raise('55000', 'too_early');
          }
          phaseEndsAt = _now();
          _advance();
        }
      case 'reopen_room':
        owner();
        if (phase == 'finished') reopen();
      case 'set_room_identity':
        lobby();
        if (!me.guest) _raise('55000', 'not_guest');
        final name = params['p_display_name'] as String?;
        if (name != null) {
          if (reservedNames.contains(name)) {
            _raise('22023', 'nickname_reserved');
          }
          if (takenNames.contains(name) ||
              _here.any((p) => p != me && p.name == name)) {
            _raise('55000', 'nickname_taken');
          }
          me.name = name;
        }
        me.avatarId = params['p_avatar_id'] as int? ?? me.avatarId;
        version++;
      default:
        throw StateError('unknown function $function');
    }
    return _state(me, null);
  }

  void _settings(Map<String, dynamic> params) {
    eraIds = (params['p_era_ids'] as List<String>?) ?? [];
    regionId = params['p_region_id'] as String?;
    kind = params['p_kind'] as String?;
    limit = params['p_round_time_limit_seconds'] as int;
  }

  /// A new room in the place of this one (the server has only one).
  Object? _create(String user, Map<String, dynamic> params) {
    if (_of(user) != null && params['p_leave_current'] != true) {
      return {'status': 'in_other_room', 'code': code, 'phase': phase};
    }
    _people.clear();
    _joins = 0;
    ownerSeat = null;
    closed = false;
    phase = 'lobby';
    phaseEndsAt = null;
    _settings(params);
    enter(user);
    return _state(_of(user)!, null);
  }

  Object? _join(String user, Map<String, dynamic> params) {
    if (params['p_code'] != code || closed) return {'status': 'not_found'};
    final me = _of(user);
    if (me != null) {
      me.seen = _now();
      return _state(me, null);
    }
    if (_people.any((p) => p.user == user && p.gone == 'kicked')) {
      return {'status': 'kicked'};
    }
    if (phase != 'lobby') return {'status': 'in_progress'};
    if (_here.length >= 10) return {'status': 'full'};
    enter(user);
    return _state(_of(user)!, null);
  }

  // ---------------------------------------------------------------- answers

  static String _time(DateTime t) =>
      t.toIso8601String().replaceFirst('Z', '+00:00');

  bool _connected(_Player p) => _now().difference(p.seen) < sec(25);

  Map<String, dynamic> _state(_Player me, int? known) => {
    'status': 'ok',
    'unchanged': known == version,
    'version': version,
    'server_now': _time(_now()),
    'connected': [
      for (final p in _here)
        if (p == me || _connected(p)) p.seat,
    ],
    if (known != version) ...{
      'room': {
        'room_id': roomId,
        'code': code,
        'kind': 'party',
        'phase': phase,
        'max_players': 10,
        'owner_seat': ownerSeat,
        'settings': {
          'era_ids': eraIds,
          'region_id': regionId,
          'kind': kind,
          'round_time_limit_seconds': limit,
        },
      },
      'me': {'seat': me.seat},
      'players': [
        for (final p in _here)
          {
            'seat': p.seat,
            'join_no': p.joinNo,
            'display_name': p.name,
            'avatar_id': p.avatarId,
            'is_guest': p.guest,
            'ready': p.ready,
          },
      ],
      if (phase != 'lobby') 'game': _game(me),
    },
  };

  Map<String, dynamic> _game(_Player me) => {
    'game_no': gameNo,
    'round_count': 5,
    'players': [
      for (final p in _inGame)
        {
          'seat': p.seat,
          'display_name': p.name,
          'avatar_id': p.avatarId,
          'is_guest': p.guest,
          'left': p.gone != null,
        },
    ],
    ...switch (phase) {
      'countdown' => {'starts_at': _time(phaseEndsAt!)},
      'playing' => _playing(me, _rounds.last),
      'result' => {
        'round_number': _rounds.last.number,
        'image': _image(_rounds.last.number),
        'skip_from': _time(_rounds.last.closedAt!.add(sec(5))),
        'ends_at': _time(phaseEndsAt!),
        'standings': _standings(_rounds.length, previous: true),
        ..._result(_rounds.last, false),
      },
      _ => {
        'ends_at': _time(phaseEndsAt!),
        'rounds': [
          for (final r in _rounds)
            {
              'round_number': r.number,
              'image': _image(r.number),
              'story': {
                'story_tr': 'Hikâye',
                'story_en': null,
                'story_source_url': null,
              },
              ..._result(r, true),
            },
        ],
        'standings': _standings(5, time: true),
      },
    },
  };

  Map<String, dynamic> _playing(_Player me, _Round r) {
    final mine = r.guesses[me];
    return {
      'round_number': r.number,
      'image': {..._image(r.number), if (leaky) 'result_title_tr': secretPlace},
      'started_at': _time(r.startedAt),
      'deadline_at': _time(r.deadlineAt),
      'submitted_seats': [for (final p in r.guesses.keys) p.seat],
      'my_guess': mine == null
          ? null
          : {
              'year': mine.year,
              'lat': mine.lat,
              'lng': mine.lng,
              if (leaky) 'round_score': secretScore,
            },
      'standings': _standings(r.number - 1),
      if (leaky) ...{
        ..._result(r, true),
        'ends_at': _time(phaseEndsAt!),
        'round_score': secretScore,
      },
    };
  }

  Map<String, dynamic> _image(int n) => {
    'storage_key': '${n.toString().padLeft(32, '0')}.webp',
    'kind': 'real',
    'width': 1600,
    'height': 1000,
  };

  FakeScore _score(_Player p, _Round r) => r.guesses[p]?.year == null
      ? (year: 0, place: 0, yearError: 0, km: 0)
      : scoring?.call(p.user, r.number) ??
            (year: 4000, place: secretScore - 4000, yearError: 5, km: 12.5);

  List<int> _closest(_Round r) {
    final km = {
      for (final MapEntry(key: p, value: g) in r.guesses.entries)
        if (g.year != null) p.seat: _score(p, r).km,
    };
    if (km.isEmpty || noAnswer) return [];
    final best = km.values.reduce((a, b) => a < b ? a : b);
    return [
      for (final MapEntry(:key, :value) in km.entries)
        if (value == best) key,
    ];
  }

  Map<String, dynamic> _result(_Round r, bool time) => {
    'answer': noAnswer
        ? null
        : {
            'year_min': secretYear,
            'year_max': secretYear,
            'lat': 12.3456,
            'lng': 65.4321,
            'acceptance_radius_km': 5,
            'location_label_tr': secretPlace,
            'location_label_en': secretPlace,
            'result_title_tr': secretPlace,
            'result_title_en': secretPlace,
            'source_url': null,
            'author': null,
            'license': null,
            'ai_model': null,
            'ai_generated_on': null,
            ...?answers?.call(r.number),
          },
    'results': [
      for (final MapEntry(key: p, value: g) in r.guesses.entries)
        {
          'seat': p.seat,
          'guess': g.year == null
              ? null
              : {'year': g.year, 'lat': g.lat, 'lng': g.lng},
          'timed_out': g.year == null,
          'year_score': _score(p, r).year,
          'location_score': _score(p, r).place,
          'round_score': _score(p, r).year + _score(p, r).place,
          'year_error': g.year == null || noAnswer
              ? null
              : _score(p, r).yearError,
          'distance_km': g.year == null || noAnswer ? null : _score(p, r).km,
          if (time) 'time_ms': 1000,
        },
    ],
    'closest_seats': _closest(r),
  };

  List<Map<String, dynamic>> _standings(
    int rounds, {
    bool previous = false,
    bool time = false,
  }) {
    if (rounds == 0) return [];
    int total(_Player p, int n) => _rounds
        .take(n)
        .map((r) => _score(p, r).year + _score(p, r).place)
        .fold(0, (a, b) => a + b);
    int? rank(_Player p, int n) => n == 0
        ? null
        : scoring == null
        ? _inGame.indexOf(p) + 1
        : _inGame.where((o) => total(o, n) > total(p, n)).length + 1;
    final people = _inGame.toList()
      ..sort((a, b) {
        final byRank = rank(a, rounds)!.compareTo(rank(b, rounds)!);
        return byRank != 0 ? byRank : a.seat.compareTo(b.seat);
      });
    return [
      for (final p in people)
        {
          'seat': p.seat,
          'total_score': total(p, rounds),
          'rank': rank(p, rounds),
          if (previous) 'previous_rank': rank(p, rounds - 1),
          if (time) 'time_ms': 5000,
        },
    ];
  }
}
