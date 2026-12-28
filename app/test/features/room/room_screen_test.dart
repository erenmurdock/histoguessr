import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/app/app_router.dart';
import 'package:histoguessr/core/auth/auth_gateway.dart';
import 'package:histoguessr/core/widgets/room_seats.dart';
import 'package:histoguessr/features/room/room_identity_storage.dart';
import 'package:histoguessr/features/room/room_state.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../helpers/fake_room_server.dart';
import '../../helpers/fake_auth_gateway.dart';

import 'room_test_env.dart';

sb.PostgrestException refused(String code) =>
    sb.PostgrestException(message: code, code: '55000');

void main() {
  group('the lobby', () {
    testWidgets('a link lets a guest straight in', (tester) async {
      final env = RoomEnv();
      await env.open(tester);
      expect(env.client.count('join_room'), 1);
      expect(find.text('Lobi'), findsOneWidget);
      expect(find.text('Kâşif 4821'), findsOneWidget);
      expect(find.text('Sen, misafir'), findsOneWidget);
      expect(find.byType(RoomPlayerCard), findsNWidgets(2));
      expect(find.byType(RoomEmptySeat), findsNWidgets(8));
      expect(find.text("10 kişiden 2'si burada, 1'i hazır"), findsOneWidget);
      // Not the owner: ready instead of start, settings only to read.
      expect(key('room-ready'), findsOneWidget);
      expect(key('room-start'), findsNothing);
      expect(key('room-settings-change'), findsNothing);
    });

    testWidgets('the owner starts, changes settings and has no ready button', (
      tester,
    ) async {
      final env = RoomEnv(user: 'owner');
      env.fill(1);
      await env.open(tester);
      expect(key('room-ready'), findsNothing);
      expect(key('room-settings-change'), findsOneWidget);
      await env.tap(tester, key('room-start'));
      expect(env.client.count('start_room'), 1);
      expect(find.text('Oyun başladı'), findsOneWidget);
    });

    testWidgets('alone: the start button is off and says why', (tester) async {
      final env = RoomEnv(user: 'owner');
      await env.open(tester);
      expect(find.text('En az 2 kişi gerekli'), findsOneWidget);
      await tester.tap(key('room-start'));
      await env.run(tester);
      expect(env.client.count('start_room'), 0);
    });

    testWidgets('ready and not ready', (tester) async {
      final env = RoomEnv();
      await env.open(tester);
      await env.tap(tester, key('room-ready'));
      expect(find.text('Hazır değilim'), findsOneWidget);
      expect(find.text("10 kişiden 2'si burada, 2'si hazır"), findsOneWidget);
      await env.tap(tester, key('room-ready'));
      expect(find.text('Hazırım'), findsOneWidget);
    });

    testWidgets('link, WhatsApp, empty seat and QR code', (tester) async {
      final env = RoomEnv();
      await env.open(tester);
      const link = 'https://pastpin.app/oda/ABC234';
      await env.tap(tester, key('room-copy'));
      expect(env.share.copied, [link]);
      expect(find.text('Link kopyalandı'), findsOneWidget);
      await env.tap(tester, key('seat-5'));
      expect(env.share.copied, [link, link]);
      await env.tap(tester, key('room-whatsapp'));
      final sent = env.share.opened.single;
      expect(sent.host, 'wa.me');
      expect(
        sent.queryParameters['text'],
        "PastPin'de odama gel! Kod: ABC234 $link",
      );
      await env.tap(tester, key('room-qr'));
      expect(find.text('Karekod'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await env.run(tester);
      expect(find.text('Karekod'), findsNothing);
      env.share.copyFails = true;
      await env.tap(tester, key('room-copy'));
      expect(
        find.text('Link kopyalanamadı. Kodu elle paylaş.'),
        findsOneWidget,
      );
    });

    testWidgets('the owner removes a player after a question', (tester) async {
      final env = RoomEnv(user: 'owner');
      env.fill(2, names: ['Defne', 'Kaan']);
      await env.open(tester);
      await env.tap(tester, key('seat-2'));
      expect(find.text('Defne odadan çıkarılsın mı?'), findsOneWidget);
      await env.tap(tester, key('confirm-other'));
      expect(env.client.count('kick_room_player'), 0);
      expect(find.text('Defne'), findsOneWidget);
      await env.tap(tester, key('seat-2'));
      await env.tap(tester, key('confirm-yes'));
      expect(env.client.count('kick_room_player'), 1);
      expect(find.text('Defne'), findsNothing);
      expect(find.text('Kaan'), findsOneWidget);
    });

    testWidgets('the question goes away when that player leaves', (
      tester,
    ) async {
      final env = RoomEnv(user: 'owner');
      env.fill(2, names: ['Defne', 'Kaan']);
      await env.open(tester);
      await env.tap(tester, key('seat-2'));
      env.server.leave('p0');
      await env.run(tester, sec(3));
      expect(key('confirm-yes'), findsNothing);
      expect(find.text('Lobi'), findsOneWidget);
    });

    testWidgets('others cannot remove anybody', (tester) async {
      final env = RoomEnv();
      await env.open(tester);
      await tester.tap(key('seat-1'));
      await env.run(tester);
      expect(key('confirm-yes'), findsNothing);
    });

    testWidgets('the owner changes the settings', (tester) async {
      final env = RoomEnv(user: 'owner');
      await env.open(tester);
      await env.tap(tester, key('room-settings-change'));
      await env.tap(tester, find.text('2 dakika'));
      await env.tap(tester, find.text('Avrupa'));
      await env.tap(tester, key('dialog-save'));
      expect(env.server.limit, 120);
      expect(env.server.regionId, 'europe');
      expect(key('dialog-save'), findsNothing);
      expect(find.text('2 dakika'), findsOneWidget);
      expect(find.text('Avrupa'), findsOneWidget);
    });

    testWidgets('a refused change stays in the window', (tester) async {
      final env = RoomEnv(user: 'owner');
      await env.open(tester);
      await env.tap(tester, key('room-settings-change'));
      await env.tap(tester, find.text('30 saniye'));
      env.server.errors['update_room_settings'] = refused('room_unavailable');
      await env.tap(tester, key('dialog-save'));
      expect(key('dialog-save'), findsOneWidget);
      expect(env.client.active.actionError, isNull);
      expect(find.text('Kaydediliyor'), findsNothing);
    });

    testWidgets('others hear about changed settings', (tester) async {
      final env = RoomEnv();
      await env.open(tester);
      env.server
        ..limit = 30
        ..version += 1;
      await env.run(tester, sec(3));
      expect(find.text('Ayarlar değişti.'), findsOneWidget);
      expect(find.text('30 saniye'), findsOneWidget);
    });

    testWidgets('the owner leaves: the next one takes over', (tester) async {
      final env = RoomEnv();
      await env.open(tester);
      env.server.leave('owner');
      await env.run(tester, sec(3));
      expect(find.text('Artık oda sahibi sensin.'), findsOneWidget);
      expect(find.text('Sen, oda sahibi'), findsOneWidget);
      expect(key('room-start'), findsOneWidget);
      expect(key('room-settings-change'), findsOneWidget);
    });

    testWidgets('an open settings window closes with the ownership', (
      tester,
    ) async {
      final env = RoomEnv(user: 'owner');
      env.fill(1);
      await env.open(tester);
      await env.tap(tester, key('room-settings-change'));
      env.server
        ..ownerSeat = 2
        ..version += 1;
      await env.run(tester, sec(3));
      expect(key('dialog-save'), findsNothing);
      expect(key('room-ready'), findsOneWidget);
    });

    testWidgets('phone: the region choice over the settings closes, too', (
      tester,
    ) async {
      final env = RoomEnv(user: 'owner');
      env.fill(1);
      await env.open(tester, size: const Size(390, 844));
      await env.tap(tester, key('room-settings-change'));
      await env.tap(tester, key('room-region'));
      expect(find.text('Okyanusya'), findsOneWidget);
      env.server.start();
      await env.run(tester, sec(3));
      expect(find.text('Okyanusya'), findsNothing);
      expect(key('dialog-save'), findsNothing);
      expect(find.text('Oyun başladı'), findsOneWidget);
    });

    testWidgets('leaving goes back to the entry page', (tester) async {
      final env = RoomEnv();
      await env.open(tester);
      await env.tap(tester, key('room-leave'));
      expect(env.client.count('leave_room'), 1);
      expect(env.path, AppRoutes.rooms);
    });

    testWidgets('a failed action says why above the button', (tester) async {
      final env = RoomEnv(user: 'owner');
      env.fill(1);
      await env.open(tester);
      env.server.errors['start_room'] = refused('not_enough_images');
      await env.tap(tester, key('room-start'));
      expect(key('room-error'), findsOneWidget);
    });

    testWidgets('lost and found connection', (tester) async {
      final env = RoomEnv();
      await env.open(tester);
      env.client.offline = true;
      await env.run(tester, sec(8));
      expect(key('room-reconnecting'), findsOneWidget);
      final asked = env.client.count('set_room_ready');
      await tester.tap(key('room-ready'));
      await env.run(tester);
      expect(env.client.count('set_room_ready'), asked);
      env.client.offline = false;
      await env.run(tester, sec(10));
      expect(key('room-reconnecting'), findsNothing);
    });

    for (final (count, words) in const [
      (2, "10 kişiden 2'si burada, 1'i hazır"),
      (8, "10 kişiden 8'i burada, 4'ü hazır"),
      (10, "10 kişiden 10'u burada, 5'i hazır"),
    ]) {
      testWidgets('$count people', (tester) async {
        final env = RoomEnv();
        // owner + others + me; every second one is ready.
        env.fill(count - 2);
        await env.open(tester);
        expect(find.byType(RoomPlayerCard), findsNWidgets(count));
        expect(find.byType(RoomEmptySeat), findsNWidgets(10 - count));
        expect(find.text(words), findsOneWidget);
      });
    }

    testWidgets('screen readers hear name, state and what a tap does', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final env = RoomEnv(user: 'owner');
      env.server.enter('p', name: 'Kaan', guest: true, ready: true);
      await env.open(tester);
      expect(
        find.bySemanticsLabel('Kaan, Misafir, Hazır, Kaan adlı oyuncuyu çıkar'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(RegExp('^Oda kodu: A B C 2 3 4')),
        findsOneWidget,
      );
      handle.dispose();
    });
  });

  group('name and avatar', () {
    const chosen = RoomIdentity(name: 'Zeynep', avatarId: 9);

    testWidgets('chosen before: sent once, not again after a reload', (
      tester,
    ) async {
      final env = RoomEnv(identity: chosen);
      await env.open(tester);
      expect(env.client.count('set_room_identity'), 1);
      expect(find.text('Zeynep'), findsOneWidget);
      expect(env.identity.stored, chosen.appliedTo(env.server.roomId));

      // Renamed by another tab; a reload must not turn it back.
      await tester.pumpWidget(const SizedBox());
      final again = RoomEnv(identity: env.identity.stored);
      await again.open(tester);
      expect(again.client.count('set_room_identity'), 0);
      expect(find.text('Kâşif 4821'), findsOneWidget);
    });

    testWidgets('nothing chosen: nothing sent', (tester) async {
      final env = RoomEnv();
      await env.open(tester);
      expect(env.client.count('set_room_identity'), 0);
    });

    testWidgets('a taken name: automatic name, own avatar, and it is said', (
      tester,
    ) async {
      final env = RoomEnv(identity: chosen);
      env.server.takenNames.add('Zeynep');
      await env.open(tester);
      expect(find.text('Kâşif 4821'), findsOneWidget);
      expect(
        find.text(
          '"Zeynep" bu odada kullanılamıyor. Adın şimdilik Kâşif 4821.',
        ),
        findsOneWidget,
      );
      expect(env.server.lastParams['set_room_identity']!['p_avatar_id'], 9);
      expect(
        env.server.lastParams['set_room_identity']!['p_display_name'],
        isNull,
      );
      expect(key('room-error'), findsNothing);
      expect(env.identity.stored.appliedRoomId, env.server.roomId);
    });

    testWidgets('a member never sends one', (tester) async {
      final env = RoomEnv(guest: false, identity: chosen);
      await env.open(tester);
      expect(env.client.count('set_room_identity'), 0);
      expect(find.text('Ada Lovelace'), findsOneWidget);
    });

    testWidgets('changed in the lobby, a taken name stays in the window', (
      tester,
    ) async {
      final env = RoomEnv();
      env.server.takenNames.add('Zeynep');
      await env.open(tester);
      await env.tap(tester, key('seat-2'));
      final field = find.descendant(
        of: key('dialog-name'),
        matching: find.byType(TextField),
      );
      await tester.enterText(field, 'a');
      await env.tap(tester, key('dialog-save'));
      expect(find.text('En az 3 karakter olmalı.'), findsOneWidget);
      expect(env.client.count('set_room_identity'), 0);
      await tester.enterText(field, 'Zeynep');
      await env.tap(tester, key('dialog-save'));
      expect(key('dialog-save'), findsOneWidget);
      await tester.enterText(field, 'Defne');
      await env.tap(tester, key('avatar-choice-7'));
      await env.tap(tester, key('dialog-save'));
      expect(key('dialog-save'), findsNothing);
      expect(find.text('Defne'), findsOneWidget);
      expect(
        env.identity.stored,
        RoomIdentity(
          name: 'Defne',
          avatarId: 7,
          appliedRoomId: env.server.roomId,
        ),
      );
    });
  });

  group('every other state', () {
    Future<RoomEnv> answered(
      WidgetTester tester,
      Map<String, dynamic> answer,
    ) async {
      final env = RoomEnv();
      env.server.joinAnswers.add(answer);
      await env.open(tester);
      return env;
    }

    testWidgets('entering', (tester) async {
      final env = RoomEnv();
      env.client.swallow.add('join_room');
      await env.open(tester);
      expect(find.text('Odaya giriliyor'), findsOneWidget);
      expect(find.text('Lobi'), findsOneWidget);
    });

    testWidgets('not found: another code, or a new room', (tester) async {
      final env = await answered(tester, {'status': 'not_found'});
      expect(find.text('Bu odayı bulamadık'), findsOneWidget);
      await tester.enterText(key('room-code-field'), 'abc-234');
      await env.tap(tester, key('room-enter'));
      expect(find.text('Lobi'), findsOneWidget);
      expect(env.client.count('join_room'), 2);
    });

    testWidgets('an address that cannot be a code asks nobody', (tester) async {
      final env = RoomEnv(location: '/oda/ABCO10');
      await env.open(tester);
      expect(find.text('Bu odayı bulamadık'), findsOneWidget);
      expect(env.client.calls, isEmpty);
      await tester.enterText(key('room-code-field'), 'ABC234');
      await tester.testTextInput.receiveAction(TextInputAction.go);
      await env.run(tester);
      expect(env.path, '/oda/ABC234');
      expect(find.text('Lobi'), findsOneWidget);
    });

    testWidgets('small letters and dashes in the address are tidied', (
      tester,
    ) async {
      final env = RoomEnv(location: '/oda/abc-234');
      await env.open(tester);
      expect(env.path, '/oda/ABC234');
      expect(find.text('Lobi'), findsOneWidget);
    });

    testWidgets('full, then a place', (tester) async {
      final env = await answered(tester, {'status': 'full'});
      expect(find.text('Oda dolu'), findsOneWidget);
      await env.tap(tester, find.text('Tekrar dene'));
      expect(find.text('Lobi'), findsOneWidget);
    });

    testWidgets('too many attempts: counts down, then try again', (
      tester,
    ) async {
      final env = await answered(tester, {
        'status': 'too_many_attempts',
        'retry_after_seconds': 90,
      });
      expect(find.text('Biraz bekle'), findsOneWidget);
      expect(find.textContaining('2 dakika sonra'), findsOneWidget);
      await env.tap(tester, find.text('Tekrar dene'));
      expect(env.client.count('join_room'), 1);
      await env.run(tester, sec(60));
      expect(find.textContaining('saniye sonra'), findsOneWidget);
      await env.run(tester, sec(31));
      expect(find.text('Şimdi tekrar deneyebilirsin.'), findsOneWidget);
      await env.tap(tester, find.text('Tekrar dene'));
      expect(find.text('Lobi'), findsOneWidget);
    });

    testWidgets('in another room: come here', (tester) async {
      final env = await answered(tester, {
        'status': 'in_other_room',
        'code': 'XYZ789',
        'phase': 'playing',
      });
      expect(find.text('Zaten bir odadasın'), findsOneWidget);
      expect(find.textContaining('oyunun yarıda kalır'), findsOneWidget);
      await env.tap(tester, find.text('Bu odaya geç'));
      expect(env.server.lastParams['join_room']!['p_leave_current'], isTrue);
      expect(find.text('Lobi'), findsOneWidget);
    });

    testWidgets('in another room: back there', (tester) async {
      final env = await answered(tester, {
        'status': 'in_other_room',
        'code': 'XYZ789',
        'phase': 'lobby',
      });
      expect(find.textContaining('oradan ayrılırsın'), findsOneWidget);
      await env.tap(tester, find.text('Eski odama dön'));
      expect(env.path, '/oda/XYZ789');
    });

    testWidgets('a running game: waits and enters by itself', (tester) async {
      final env = RoomEnv();
      env.fill(1);
      env.server.start();
      await env.open(tester);
      expect(find.text('Oyun sürüyor'), findsOneWidget);
      env.server.reopen();
      await env.run(tester, sec(6));
      expect(find.text('Lobi'), findsOneWidget);
    });

    testWidgets('full after the wait', (tester) async {
      final env = RoomEnv();
      env.server.start();
      await env.open(tester);
      env.server.joinAnswers.add({'status': 'full'});
      await env.run(tester, sec(6));
      expect(find.text('Oda doldu'), findsOneWidget);
    });

    testWidgets('removed', (tester) async {
      final env = RoomEnv();
      await env.open(tester);
      env.server.leave('me', 'kicked');
      await env.run(tester, sec(3));
      expect(find.text('Odadan çıkarıldın'), findsOneWidget);
      await env.tap(tester, find.text('Oda kur'));
      expect(env.path, AppRoutes.rooms);
    });

    testWidgets('closed', (tester) async {
      final env = RoomEnv();
      await env.open(tester);
      env.server.close();
      await env.run(tester, sec(3));
      expect(find.text('Oda kapandı'), findsOneWidget);
    });

    testWidgets('left in another tab', (tester) async {
      final env = RoomEnv();
      await env.open(tester);
      env.server.leave('me');
      await env.run(tester, sec(3));
      expect(find.text('Odadan ayrıldın'), findsOneWidget);
      await env.tap(tester, find.text('Odaya dön'));
      expect(find.text('Lobi'), findsOneWidget);
    });

    testWidgets('another account, then signed out', (tester) async {
      final env = RoomEnv();
      await env.open(tester);
      final FakeAuthGateway auth = env.client.auth;
      auth.set(const AuthSnapshot(userId: 'x', isAnonymous: false));
      await env.run(tester);
      expect(find.text('Hesabın değişti'), findsOneWidget);
      auth.set(const AuthSnapshot(userId: 'me', isAnonymous: true));
      await env.tap(tester, find.text('Bu hesapla gir'));
      expect(find.text('Lobi'), findsOneWidget);
      auth.set(null);
      await env.run(tester);
      expect(find.text('Oturumun kapandı'), findsOneWidget);
    });

    testWidgets('broken', (tester) async {
      final env = RoomEnv();
      env.server.garbled = 3;
      await env.open(tester);
      await env.run(tester, sec(10));
      expect(find.text('Odaya girilemedi'), findsOneWidget);
      await env.tap(tester, find.text('Tekrar dene'));
      expect(find.text('Lobi'), findsOneWidget);
    });

    testWidgets('the game: a placeholder that can be left', (tester) async {
      final env = RoomEnv();
      await env.open(tester);
      env.server.start();
      await env.run(tester, sec(3));
      expect(find.text('Oyun başladı'), findsOneWidget);
      expect(env.client.state, isA<RoomActive>());
      await env.tap(tester, find.text('Odadan ayrıl'));
      expect(env.path, AppRoutes.rooms);
    });
  });

  testWidgets('leaving the page while an action runs is quiet', (tester) async {
    final env = RoomEnv(
      identity: const RoomIdentity(name: 'Zeynep', avatarId: 9),
    );
    env.client.slowReply['set_room_identity'] = sec(5);
    await env.open(tester);
    env.router.go('/');
    await env.run(tester, sec(10));
    expect(tester.takeException(), isNull);
    expect(env.world.ticking, 0);
  });

  testWidgets('English', (tester) async {
    final env = RoomEnv(locale: const Locale('en'));
    env.fill(2);
    await env.open(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Lobi'), findsNothing);
  });
}
