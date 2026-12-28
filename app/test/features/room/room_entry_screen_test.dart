import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/models/game_models.dart';
import 'package:histoguessr/core/widgets/interactive_surface.dart';
import 'package:histoguessr/features/room/room_identity_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'room_test_env.dart';

const phone = Size(390, 844);

void main() {
  RoomEnv entry({
    bool guest = true,
    RoomIdentity identity = RoomIdentity.none,
  }) => RoomEnv(location: '/oda', guest: guest, identity: identity);

  String codeText(WidgetTester tester) =>
      tester.widget<TextField>(key('room-code-field')).controller!.text;

  group('set a room up', () {
    testWidgets('defaults, then the lobby of the new room', (tester) async {
      final env = entry();
      await env.open(tester);
      await env.tap(tester, key('room-create'));
      expect(env.client.count('create_room'), 1);
      final p = env.server.lastParams['create_room']!;
      expect(p['p_era_ids'], isNull);
      expect(p['p_region_id'], isNull);
      expect(p['p_kind'], isNull);
      expect(p['p_round_time_limit_seconds'], 60);
      expect(p['p_leave_current'], false);
      expect(env.path, '/oda/ABC234');
      expect(find.text('Lobi'), findsOneWidget);
      expect(find.text('Sen, oda sahibi'), findsOneWidget);
    });

    testWidgets('the chosen settings are sent', (tester) async {
      final env = entry();
      await env.open(tester);
      for (final t in ['Antik', 'Türkiye', '30 saniye', 'Gerçek']) {
        await env.tap(tester, find.text(t));
      }
      await env.tap(tester, key('room-create'));
      final p = env.server.lastParams['create_room']!;
      expect(p['p_era_ids'], hasLength(1));
      expect(p['p_region_id'], 'turkey');
      expect(p['p_kind'], 'real');
      expect(p['p_round_time_limit_seconds'], 30);
    });

    testWidgets('phone: region and era in sheets', (tester) async {
      final env = entry();
      await env.open(tester, size: phone);
      await env.tap(tester, key('room-region'));
      await env.tap(tester, find.text('Türkiye'));
      expect(find.text('Asya'), findsNothing, reason: 'closed by the choice');
      await env.tap(tester, key('room-era'));
      await env.tap(tester, find.text('Antik'));
      await env.tap(tester, find.text('Orta Çağ'));
      await env.tap(tester, key('sheet-close'));
      await env.tap(tester, key('room-create'));
      final p = env.server.lastParams['create_room']!;
      expect(p['p_region_id'], 'turkey');
      expect(p['p_era_ids'], hasLength(2));
    });

    testWidgets('two quick taps make one room', (tester) async {
      final env = entry();
      await env.open(tester);
      await tester.tap(key('room-create'));
      await tester.tap(key('room-create'));
      await env.run(tester);
      expect(env.client.count('create_room'), 1);
    });

    testWidgets('in another room: asks before leaving it', (tester) async {
      final env = entry();
      env.server.enter('me', name: 'Kâşif 4821');
      await env.open(tester);
      await env.tap(tester, key('room-create'));
      expect(find.text('Zaten bir odadasın'), findsOneWidget);
      expect(env.path, '/oda');
      await env.tap(tester, key('confirm-yes'));
      expect(env.server.lastParams['create_room']!['p_leave_current'], true);
      expect(env.path, '/oda/ABC234');
    });

    testWidgets('in another room: back there', (tester) async {
      final env = entry();
      env.server.enter('me', name: 'Kâşif 4821');
      await env.open(tester);
      await env.tap(tester, key('room-create'));
      await env.tap(tester, key('confirm-other'));
      expect(env.client.count('create_room'), 1);
      expect(env.path, '/oda/ABC234');
    });

    testWidgets('too few photos: said, and the button is off', (tester) async {
      final env = entry();
      env.api.countFor = (f) => FreeGameCount(
        count: f.regionId == null ? 42 : 3,
        enough: f.regionId == null,
      );
      await env.open(tester);
      await env.tap(tester, find.text('Türkiye'));
      expect(
        find.text('Bu seçimle yeterli fotoğraf yok. Seçimi genişlet.'),
        findsOneWidget,
      );
      await tester.tap(key('room-create'), warnIfMissed: false);
      await env.run(tester);
      expect(env.client.count('create_room'), 0);
      await env.tap(tester, find.text('Dünya'));
      expect(key('create-problem'), findsNothing);
    });

    testWidgets('a failed count does not block', (tester) async {
      final env = entry();
      env.api.countFor = (_) =>
          throw const sb.PostgrestException(message: 'boom');
      await env.open(tester);
      await env.tap(tester, key('room-create'));
      expect(env.path, '/oda/ABC234');
    });

    testWidgets('an error is shown, the button works again', (tester) async {
      final env = entry();
      env.server.errors['create_room'] = const sb.PostgrestException(
        message: 'room_create_limited',
        code: '55000',
      );
      await env.open(tester);
      await env.tap(tester, key('room-create'));
      expect(key('create-problem'), findsOneWidget);
      env.server.errors.clear();
      await env.tap(tester, key('room-create'));
      expect(env.path, '/oda/ABC234');
    });
  });

  group('enter with a code', () {
    for (final typed in [
      'abc234',
      'ABC-234',
      ' abc 234 ',
      'https://pastpin.app/oda/ABC234',
      "PastPin'de odama gel! Kod: ABC234 https://pastpin.app/oda/abc234",
    ]) {
      testWidgets('"$typed"', (tester) async {
        final env = entry();
        await env.open(tester);
        await tester.enterText(key('room-code-field'), typed);
        expect(codeText(tester), 'ABC234');
        await env.run(tester);
        expect(env.path, '/oda', reason: 'nothing is sent by itself');
        await env.tap(tester, key('room-enter'));
        expect(env.path, '/oda/ABC234');
        expect(find.text('Lobi'), findsOneWidget);
      });
    }

    testWidgets('Enter on the keyboard sends it', (tester) async {
      final env = entry();
      await env.open(tester);
      await tester.enterText(key('room-code-field'), 'abc234');
      await tester.testTextInput.receiveAction(TextInputAction.go);
      await env.run(tester);
      expect(env.path, '/oda/ABC234');
    });

    testWidgets('a character no code has is left out and said', (tester) async {
      final env = entry();
      await env.open(tester);
      await tester.enterText(key('room-code-field'), 'ab0');
      await tester.pump();
      expect(codeText(tester), 'AB');
      expect(find.text('Bu karakter kodlarda kullanılmaz'), findsOneWidget);
      await tester.enterText(key('room-code-field'), 'abc');
      await tester.pump();
      expect(find.text('Bu karakter kodlarda kullanılmaz'), findsNothing);
    });

    testWidgets('an incomplete code asks nobody', (tester) async {
      final env = entry();
      await env.open(tester);
      await tester.enterText(key('room-code-field'), 'abc');
      await env.tap(tester, key('room-enter'));
      expect(env.path, '/oda');
      expect(env.client.count('join_room'), 0);
    });
  });

  group('how a guest looks', () {
    testWidgets('starts with the automatic name, nothing is stored', (
      tester,
    ) async {
      final env = entry();
      await env.open(tester);
      expect(find.text('Kâşif 4821'), findsOneWidget);
      expect(env.identity.stored, RoomIdentity.none);
    });

    testWidgets('the written name is kept and used in the room', (
      tester,
    ) async {
      final env = entry();
      await env.open(tester);
      await tester.enterText(key('identity-name'), 'Zeynep');
      await env.run(tester);
      expect(env.identity.stored, const RoomIdentity(name: 'Zeynep'));
      await env.tap(tester, key('room-create'));
      expect(
        env.server.lastParams['set_room_identity']!['p_display_name'],
        'Zeynep',
      );
      expect(find.text('Zeynep'), findsOneWidget);
    });

    testWidgets('a stored name comes back', (tester) async {
      final env = entry(
        identity: const RoomIdentity(name: 'Zeynep', avatarId: 9),
      );
      await env.open(tester);
      expect(find.text('Zeynep'), findsOneWidget);
      expect(find.text('Kâşif 4821'), findsNothing);
    });

    testWidgets('a name that cannot be used stops here and says why', (
      tester,
    ) async {
      final env = entry();
      await env.open(tester);
      await tester.enterText(key('identity-name'), 'ab');
      await env.tap(tester, key('room-create'));
      expect(find.text('En az 3 karakter olmalı.'), findsOneWidget);
      expect(env.client.count('create_room'), 0);
      expect(env.identity.stored.name, isNull);
    });

    testWidgets('phone: name and avatar in a window', (tester) async {
      final env = entry();
      await env.open(tester, size: phone);
      await env.tap(tester, key('identity-change'));
      await tester.enterText(
        find.descendant(
          of: key('dialog-name'),
          matching: find.byType(TextField),
        ),
        'Defne',
      );
      await env.tap(tester, key('avatar-choice-7'));
      await env.tap(tester, key('dialog-save'));
      expect(find.text('Defne'), findsOneWidget);
      expect(
        env.identity.stored,
        const RoomIdentity(name: 'Defne', avatarId: 7),
      );
    });

    testWidgets('a member: from the profile, changed there', (tester) async {
      final env = entry(guest: false);
      await env.open(tester);
      expect(find.text('Ada Lovelace'), findsOneWidget);
      expect(find.text('Profilinden geliyor'), findsOneWidget);
      expect(key('identity-name'), findsNothing);
      await tester.ensureVisible(key('identity-change'));
      await tester.tap(key('identity-change'));
      await tester.pump();
      expect(env.path, '/profil');
      // The profile page itself is not part of this test.
      await tester.pumpWidget(const SizedBox());
      tester.takeException();
    });
  });

  for (final path in ['/oyna', '/gunluk']) {
    testWidgets('$path does not lead to rooms', (tester) async {
      final env = RoomEnv(location: path);
      await env.open(tester);
      expect(find.text('Arkadaşlarla'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      tester.takeException();
    });
  }

  testWidgets('leaving while the room is being set up is quiet', (
    tester,
  ) async {
    final env = entry();
    await env.open(tester);
    await tester.tap(key('room-create'));
    env.router.go('/oyna');
    await env.run(tester);
    expect(tester.takeException(), isNull);
    expect(env.path, '/oyna');
  });

  testWidgets('the whole page works with the keyboard', (tester) async {
    final env = entry();
    await env.open(tester);
    final reached = <String>{};
    for (var i = 0; i < 45; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final context = FocusManager.instance.primaryFocus?.context;
      if (context == null) continue;
      context.visitAncestorElements((e) {
        final w = e.widget;
        if (w is InteractiveSurface) reached.add(w.semanticLabel);
        if (w is TextField) reached.add('${w.key}');
        return w is! InteractiveSurface && w is! TextField;
      });
    }
    expect(
      reached,
      containsAll([
        'Türkiye',
        '2 dakika',
        'Gerçek',
        'Odayı kur',
        'Odaya gir',
        'Avatarı değiştir',
        "[<'room-code-field'>]",
        "[<'identity-name'>]",
      ]),
    );
  });
}
