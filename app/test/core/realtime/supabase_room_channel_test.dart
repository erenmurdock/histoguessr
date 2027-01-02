import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/realtime/room_channel.dart';
import 'package:histoguessr/core/realtime/supabase_room_channel.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

const _topic = 'room:0123456789abcdef0123456789abcdef';

String _jwt(int n) {
  String part(Object o) =>
      base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  final exp = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
  return '${part({'alg': 'HS256', 'typ': 'JWT'})}.'
      '${part({'sub': 'u1', 'exp': exp, 'n': n, 'role': 'authenticated'})}.sig';
}

/// Supabase on localhost, as far as these tests need it: a token endpoint and
/// the Realtime socket (protocol 2.0.0).
class _Server {
  late final HttpServer http;
  final List<WebSocket> sockets = [];
  final List<Uri> addresses = [];

  /// Everything the client sent: [join_ref, ref, topic, event, payload].
  final List<List<dynamic>> messages = [];
  final List<String> tokens = [];
  bool refuse = false;
  List<dynamic>? _lastJoin;

  Future<void> start() async {
    http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    http.listen((request) async {
      if (request.uri.path.startsWith('/realtime/')) {
        addresses.add(request.uri);
        final socket = await WebSocketTransformer.upgrade(request);
        sockets.add(socket);
        socket.listen((data) => _onMessage(socket, data as String));
        return;
      }
      final token = _jwt(tokens.length);
      tokens.add(token);
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'access_token': token,
          'token_type': 'bearer',
          'expires_in': 3600,
          'refresh_token': 'r${tokens.length}',
          'user': {
            'id': 'u1',
            'aud': 'authenticated',
            'app_metadata': <String, dynamic>{},
            'user_metadata': <String, dynamic>{},
            'created_at': '2027-01-01T00:00:00Z',
          },
        }),
      );
      await request.response.close();
    });
  }

  void _onMessage(WebSocket socket, String data) {
    final m = jsonDecode(data) as List<dynamic>;
    messages.add(m);
    final event = m[3];
    if (event == 'phx_join') _lastJoin = m;
    if (event == 'access_token') return;
    final no = event == 'phx_join' && refuse;
    _send(socket, [
      m[0],
      m[1],
      m[2],
      'phx_reply',
      {
        'status': no ? 'error' : 'ok',
        'response': no
            ? {'reason': 'Unauthorized: $_topic'}
            : {'postgres_changes': <Object>[]},
      },
    ]);
  }

  void _send(WebSocket socket, List<Object?> message) =>
      socket.add(jsonEncode(message));

  void ring(Object? payload, {String event = 'room'}) => _send(sockets.last, [
    null,
    null,
    'realtime:$_topic',
    'broadcast',
    {'type': 'broadcast', 'event': event, 'payload': payload},
  ]);

  /// The server ends the channel (for example: the token ran out).
  void endChannel() {
    _send(sockets.last, [
      _lastJoin![0],
      _lastJoin![1],
      _lastJoin![2],
      'phx_close',
      <String, Object>{},
    ]);
  }

  List<List<dynamic>> sent(String event) => [
    for (final m in messages)
      if (m[3] == event) m,
  ];

  Future<void> stop() async {
    for (final s in sockets) {
      await s.close();
    }
    await http.close(force: true);
  }
}

void main() {
  late _Server server;
  late sb.SupabaseClient client;
  late SupabaseRoomChannels channels;
  final events = <RoomChannelEvent>[];
  final rings = <int?>[];

  setUp(() async {
    events.clear();
    rings.clear();
    server = _Server();
    await server.start();
    client = sb.SupabaseClient(
      'http://127.0.0.1:${server.http.port}',
      'sb_publishable_test',
      authOptions: const sb.AuthClientOptions(
        autoRefreshToken: false,
        authFlowType: sb.AuthFlowType.implicit,
      ),
    );
    await client.auth.setSession('r0');
    channels = SupabaseRoomChannels.fromClient(client);
  });
  tearDown(() async {
    await client.dispose();
    await server.stop();
  });

  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 400; i++) {
      if (done()) return;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    fail('did not happen: $events, $rings');
  }

  RoomChannel open() =>
      channels.open(_topic, onEvent: events.add, onRing: rings.add);

  test('joins privately, with the session, without presence', () async {
    open();
    await until(() => events.isNotEmpty);
    expect(events, [RoomChannelEvent.joined]);
    final join = server.sent('phx_join').single;
    expect(join[2], 'realtime:$_topic');
    final payload = join[4] as Map<String, dynamic>;
    final config = payload['config'] as Map<String, dynamic>;
    expect(config['private'], isTrue);
    expect((config['presence'] as Map)['enabled'], isFalse);
    expect(config['postgres_changes'], isEmpty);
    expect(payload['access_token'], server.tokens.last);
    // The address carries the public key only.
    final address = server.addresses.single.toString();
    expect(address, contains('sb_publishable_test'));
    expect(address, isNot(contains(server.tokens.last)));
    expect(address, isNot(contains('room')));
  });

  test('rings with the version; odd messages do not hurt', () async {
    open();
    await until(() => events.isNotEmpty);
    server
      ..ring({'v': 57, 'id': 'x'})
      ..ring({'v': 'text'})
      ..ring(null)
      ..ring({'v': 1}, event: 'other')
      ..ring({'v': 58});
    await until(() => rings.contains(58));
    expect(rings, [57, null, null, 58]);
  });

  test('a renewed session reaches the open channel by itself', () async {
    open();
    await until(() => events.isNotEmpty);
    await client.auth.refreshSession();
    await until(() => server.sent('access_token').isNotEmpty);
    final message = server.sent('access_token').last;
    expect(message[2], 'realtime:$_topic');
    expect((message[4] as Map)['access_token'], server.tokens.last);
    expect(server.tokens, hasLength(2));
    expect(server.sent('phx_join'), hasLength(1));
    expect(events, [RoomChannelEvent.joined]);
  });

  test('refused: told once, and not tried again on its own', () async {
    server.refuse = true;
    final channel = open();
    await until(() => events.isNotEmpty);
    expect(events, [RoomChannelEvent.refused]);
    channel.close();
    expect(client.getChannels(), isEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    expect(server.sent('phx_join'), hasLength(1));
    expect(events, hasLength(1));
  });

  test('the server ends the channel: refused', () async {
    open();
    await until(() => events.isNotEmpty);
    server.endChannel();
    await until(() => events.length > 1);
    expect(events.last, RoomChannelEvent.refused);
  });

  test('a dropped connection comes back with the newest token', () async {
    open();
    await until(() => events.isNotEmpty);
    await server.sockets.last.close();
    await until(() => events.length > 1);
    expect(events[1], RoomChannelEvent.lost);
    await until(
      () => events.last == RoomChannelEvent.joined && events.length > 2,
    );
    expect(server.sockets, hasLength(2));
    final join = server.sent('phx_join').last;
    expect((join[4] as Map)['access_token'], server.tokens.last);
  });

  test('close leaves the channel, says nothing, may be repeated', () async {
    final channel = open();
    await until(() => events.isNotEmpty);
    channel
      ..close()
      ..close();
    expect(client.getChannels(), isEmpty);
    await until(() => server.sent('phx_leave').isNotEmpty);
    server.ring({'v': 9});
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(events, [RoomChannelEvent.joined]);
    expect(rings, isEmpty);
  });

  test('closed before it was joined', () async {
    open().close();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(client.getChannels(), isEmpty);
    expect(events, isEmpty);
  });

  test('nothing there to connect to: lost, never an error', () async {
    await server.http.close(force: true);
    final channel = open();
    await until(() => events.isNotEmpty);
    expect(events.toSet(), {RoomChannelEvent.lost});
    channel.close();
  });

  test('only this file knows Realtime', () {
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      if (f.path.endsWith('supabase_room_channel.dart')) continue;
      final code = f.readAsStringSync();
      expect(
        code,
        isNot(matches(r'RealtimeClient|RealtimeChannel|\.channel\(')),
        reason: f.path,
      );
    }
  });
}
