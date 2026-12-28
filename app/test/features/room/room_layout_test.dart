import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/widgets/interactive_surface.dart';
import 'package:histoguessr/features/room/room_identity_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../helpers/golden_helpers.dart';
import '../../helpers/tap_target_audit.dart';
import 'room_test_env.dart';

const desktops = [
  Size(1920, 910),
  Size(1536, 730),
  Size(1440, 800),
  Size(1366, 650),
];
const others = [
  Size(360, 740),
  Size(390, 844),
  Size(844, 390),
  Size(932, 430),
  Size(768, 1024),
  Size(1024, 768),
];
const longNames = [
  'Büyükanne Şükriye H.',
  'WWWWWWWWWWWWWWWWWWWW',
  'Defne',
  'Kâşif 4821',
];

/// How far the page itself can be scrolled.
double scrollable(WidgetTester tester) => tester
    .stateList<ScrollableState>(find.byType(Scrollable))
    .where((s) => axisDirectionToAxis(s.axisDirection) == Axis.vertical)
    .where((s) => s.context.findAncestorWidgetOfExactType<TextField>() == null)
    .map((s) => s.position.maxScrollExtent)
    .fold(0, (a, b) => a > b ? a : b);

void main() {
  // Real fonts: the test font is much wider.
  setUpAll(loadGoldenFonts);

  void sound(WidgetTester tester) {
    expect(tester.takeException(), isNull);
    expect(smallTapTargets(tester), isEmpty);
  }

  for (final size in [...desktops, ...others]) {
    final desktop = desktops.contains(size);
    final name = '${size.width.toInt()}x${size.height.toInt()}';

    testWidgets('entry $name', (tester) async {
      final handle = tester.ensureSemantics();
      final env = RoomEnv(location: '/oda');
      await env.open(tester, size: size);
      sound(tester);
      if (desktop) expect(scrollable(tester), 0);
      handle.dispose();
    });

    for (final count in [1, 2, 8, 10]) {
      testWidgets('lobby $name, $count people', (tester) async {
        final handle = tester.ensureSemantics();
        final env = RoomEnv(user: 'owner');
        env.fill(count - 1, names: longNames);
        await env.open(tester, size: size);
        sound(tester);
        if (desktop) expect(scrollable(tester), 0);
        // Nothing beside the page, whatever its width.
        expect(tester.getRect(key('seat-10')).right, lessThan(size.width));
        handle.dispose();
      });
    }

    testWidgets('closed $name', (tester) async {
      final handle = tester.ensureSemantics();
      final env = RoomEnv();
      env.fill(8, names: longNames);
      await env.open(tester, size: size);
      env.server.close();
      await env.run(tester, const Duration(seconds: 3));
      expect(find.text('Oda kapandı'), findsOneWidget);
      sound(tester);
      if (desktop) expect(scrollable(tester), 0);
      handle.dispose();
    });

    testWidgets('lobby $name: a refused action, then no connection', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final env = RoomEnv();
      env.fill(8, names: longNames);
      await env.open(tester, size: size);
      env.server.errors['set_room_ready'] = const sb.PostgrestException(
        message: 'room_not_in_lobby',
        code: '55000',
      );
      await env.tap(tester, key('room-ready'));
      expect(key('room-error'), findsOneWidget);
      sound(tester);
      if (desktop) expect(scrollable(tester), 0);
      env.client.offline = true;
      await env.run(tester, const Duration(seconds: 15));
      expect(key('room-reconnecting'), findsOneWidget);
      sound(tester);
      if (desktop) expect(scrollable(tester), 0);
      handle.dispose();
    });

    testWidgets('not found $name', (tester) async {
      final handle = tester.ensureSemantics();
      final env = RoomEnv(location: '/oda/ZZZZZZ');
      await env.open(tester, size: size);
      expect(find.text('Bu odayı bulamadık'), findsOneWidget);
      sound(tester);
      if (desktop) expect(scrollable(tester), 0);
      handle.dispose();
    });

    testWidgets('windows $name', (tester) async {
      final handle = tester.ensureSemantics();
      final env = RoomEnv(user: 'owner');
      env.fill(1, names: longNames);
      await env.open(tester, size: size);
      Future<void> window(String open, String close) async {
        await env.tap(tester, key(open));
        expect(key(close), findsOneWidget, reason: open);
        sound(tester);
        await env.tap(tester, key(close));
        expect(key(close), findsNothing, reason: open);
      }

      await window('seat-1', 'dialog-cancel');
      await window('seat-2', 'confirm-other');
      await window('room-qr', 'qr-close');
      await window('room-settings-change', 'dialog-cancel');
      handle.dispose();
    });
  }

  testWidgets('a phone shows whole states and automatic names', (tester) async {
    final env = RoomEnv(user: 'owner');
    env.server.enter('a', name: 'Kâşif 4821', guest: true);
    await env.open(tester, size: const Size(390, 844));
    await env.run(tester, const Duration(seconds: 30));
    expect(find.text('Bağlantı yok'), findsOneWidget);
    for (final text in ['Kâşif 4821', 'Bağlantı yok']) {
      final p = tester.renderObject(
        find.descendant(of: find.text(text), matching: find.byType(RichText)),
      );
      expect((p as dynamic).didExceedMaxLines, isFalse, reason: text);
    }
  });

  testWidgets('the lobby works with the keyboard, Esc closes a window', (
    tester,
  ) async {
    final env = RoomEnv(user: 'owner');
    env.fill(1, names: ['Defne']);
    await env.open(tester);
    final reached = <String>{};
    String? focused() => FocusManager.instance.primaryFocus?.context
        ?.findAncestorWidgetOfExactType<InteractiveSurface>()
        ?.semanticLabel;
    for (var i = 0; i < 25; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      if (focused() case final f?) reached.add(f);
    }
    expect(
      reached,
      containsAll([
        'Odadan ayrıl',
        'Linki kopyala',
        "WhatsApp'ta paylaş",
        'Karekodu göster',
        'Boş koltuk, linki kopyala',
        startsWith('Oyunu başlat'),
        startsWith('Defne'),
      ]),
    );
    while (!(focused() ?? '').startsWith('Defne')) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await env.run(tester);
    expect(key('confirm-yes'), findsOneWidget);
    // Enter now gives the harmless answer or none; Esc closes.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await env.run(tester);
    expect(key('confirm-yes'), findsNothing);
    expect(env.client.count('kick_room_player'), 0);
  });

  testWidgets('with reduced motion everything is there at once', (
    tester,
  ) async {
    final env = RoomEnv(
      reduceMotion: true,
      identity: const RoomIdentity(name: 'Zeynep'),
    );
    await env.open(tester);
    expect(find.text('Lobi'), findsOneWidget);
    expect(find.text('Zeynep'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
  });
}
