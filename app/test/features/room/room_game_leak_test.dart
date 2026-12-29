import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/features/room/room_state.dart';

import '../../helpers/fake_room_server.dart';
import 'room_test_env.dart';

/// A13.6: while a round is open the page knows neither its answer nor any
/// points, whatever a broken server adds, and nothing of the last result
/// stays behind.
void main() {
  const secrets = [
    '${FakeRoomServer.secretYear}',
    FakeRoomServer.secretPlace,
    '${FakeRoomServer.secretScore}',
    '7.321',
    '12.3456',
    '65.4321',
  ];

  /// Everything on the page: widgets with their fields, states, render
  /// objects and the semantics tree.
  String page(WidgetTester tester) => [
    WidgetsBinding.instance.rootElement!.toStringDeep(
      minLevel: DiagnosticLevel.debug,
    ),
    for (final w in tester.allWidgets) ...[
      if (w is Text) w.data ?? w.textSpan!.toPlainText(),
      if (w is Semantics) '${w.properties.label} ${w.properties.value}',
    ],
    tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!
        .toStringDeep(childOrder: DebugSemanticsDumpOrder.traversalOrder),
  ].join('\n');

  for (final size in const [Size(1536, 730), Size(390, 844)]) {
    testWidgets('an open round tells nothing, ${size.width}', (tester) async {
      final handle = tester.ensureSemantics();
      final env = RoomEnv(user: 'owner');
      env.fill(2);
      env.server.leaky = true;
      await env.open(tester, size: size);
      env.server.start();
      await env.run(tester, sec(4));

      var leaked = 0;
      void silent(String where) {
        expect(env.client.active.phase, isA<PlayingPhase>());
        final sent = env.server.lastAnswer['get_room_state']! as Map;
        if (sent['unchanged'] != true) {
          leaked++;
          expect('$sent', contains(FakeRoomServer.secretPlace));
        }
        final text = page(tester);
        for (final s in secrets) {
          expect(text.contains(s), isFalse, reason: '$where: $s');
        }
        final overlay = env.map.lastConfig!.overlay;
        expect(overlay.correct, isNull);
        expect(overlay.correctLabel, isNull);
        expect(overlay.players, isEmpty);
      }

      for (var round = 1; round <= 2; round++) {
        silent('round $round, open');
        env.server.guess('p0');
        await env.run(tester, sec(3));
        if (size.width < 900) await env.tap(tester, find.text('Nerede?'));
        await tester.tap(key('fake-map'));
        await tester.pump();
        silent('round $round, pin');
        await tester.tap(key('room-submit'));
        await env.run(tester, sec(3));
        expect(find.text('Tahminin gönderildi'), findsOneWidget);
        silent('round $round, sent');
        env.server.guess('p1');
        await env.run(tester, sec(3));
        // The same search does find them once the round is closed.
        final text = page(tester);
        expect(text, contains(FakeRoomServer.secretPlace));
        expect(text, contains('${FakeRoomServer.secretYear}'));
        expect(text, contains('7.321'));
        await env.run(tester, sec(10));
      }
      expect(leaked, greaterThan(0));
      handle.dispose();
    });
  }
}
