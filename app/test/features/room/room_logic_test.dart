import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/auth/return_path.dart';
import 'package:histoguessr/core/room/room_code.dart';
import 'package:histoguessr/core/telemetry/sentry_scrubber.dart';
import 'package:histoguessr/features/room/room_identity_storage.dart';
import 'package:histoguessr/features/room/room_link.dart';
import 'package:histoguessr/features/room/room_setup.dart';
import 'package:histoguessr/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('codes', () {
    test('reading what is typed', () {
      expect(readRoomCode('k7m-3pq'), (code: 'K7M3PQ', rejected: false));
      expect(readRoomCode('k7m 3pq extra'.substring(0, 7)).code, 'K7M3PQ');
      expect(readRoomCode('K7M3PQZZ').code, 'K7M3PQ');
      expect(readRoomCode(''), (code: '', rejected: false));
      for (final c in ['I', 'L', 'O', 'U', '0', '1', 'i', 'ı', 'İ', 'ş', '!']) {
        expect(readRoomCode('K$c'), (code: 'K', rejected: true), reason: c);
      }
    });

    test('addresses', () {
      expect(parseRoomCode('abc234'), 'ABC234');
      expect(parseRoomCode('abc-234'), 'ABC234');
      for (final bad in [
        '',
        'ABC23',
        'ABC2345',
        'ABC230',
        'ABC23O',
        'a/b234',
      ]) {
        expect(parseRoomCode(bad), isNull, reason: bad);
      }
    });
  });

  test('return paths', () {
    expect(sanitizeReturnPath('/oda'), '/oda');
    expect(sanitizeReturnPath('/oda/ABC234'), '/oda/ABC234');
    expect(sanitizeReturnPath('/oda/ABC234?x=1'), '/oda/ABC234');
    for (final bad in [
      '/oda/',
      '/oda/ABC23',
      '/oda/ABC234/x',
      '/oda/ABC23O',
      '/oda//evil.com',
      r'/oda/\evil',
      '/oda/%41BC234',
      '/odam',
    ]) {
      expect(sanitizeReturnPath(bad), '/oyna', reason: bad);
    }
  });

  test('Sentry never sees a code', () {
    expect(
      maskUrl('https://x.example/oda/ABC234?a=1'),
      'https://x.example/oda/:kod',
    );
    expect(maskUrl('/oda/abc-234'), '/oda/:kod');
    expect(maskUrl('/oda'), '/oda');
  });

  group('the guest identity of this browser', () {
    test('comes back as it was', () {
      const id = RoomIdentity(name: 'Zeynep', avatarId: 9, appliedRoomId: 'r');
      expect(RoomIdentity.decode(id.encode()), id);
      expect(
        RoomIdentity.decode(RoomIdentity.none.encode()),
        RoomIdentity.none,
      );
    });

    test('unusable content counts as not chosen', () {
      for (final raw in [null, '', 'x', '[]', '{"name":5,"avatar":"a"}']) {
        expect(RoomIdentity.decode(raw), RoomIdentity.none, reason: '$raw');
      }
      expect(
        RoomIdentity.decode('{"name":"<b>","avatar":13}'),
        RoomIdentity.none,
      );
    });

    test('is stored', () async {
      SharedPreferences.setMockInitialValues({});
      const storage = SharedPrefsRoomIdentityStorage();
      expect(await storage.load(), RoomIdentity.none);
      const id = RoomIdentity(name: 'Zeynep');
      await storage.save(id);
      expect(await storage.load(), id);
    });
  });

  group('the link', () {
    final live = Uri.parse('https://pastpin.app/oda/ABC234?x=1#y');
    final local = Uri.parse('http://localhost:5000/oda');

    test('points to the public address, on this computer to the page', () {
      Uri base(String url, Uri page) =>
          roomLinkBase(publicUrl: url, page: page);
      expect(
        roomLink(base('https://pastpin.app', live), 'ABC234').toString(),
        'https://pastpin.app/oda/ABC234',
      );
      expect(
        roomLink(base('https://pastpin.app', local), 'ABC234').toString(),
        'http://localhost:5000/oda/ABC234',
      );
      expect(
        roomLink(base('', live), 'ABC234').toString(),
        'https://pastpin.app/oda/ABC234',
      );
      expect(roomAddress(base('', local)), 'localhost:5000/oda');
    });
  });

  test('settings: a round trip keeps every choice', () {
    const setup = RoomSetup(seconds: 120);
    expect(setup.toSettings().roundTimeLimitSeconds, 120);
    expect(RoomSetup.of(setup.toSettings()), setup);
    expect(const RoomSetup().seconds, 60);
  });

  test('Turkish number endings, 1 to 10', () {
    final l = lookupAppLocalizations(const Locale('tr'));
    const ends = [
      "1'i",
      "2'si",
      "3'ü",
      "4'ü",
      "5'i",
      "6'sı",
      "7'si",
      "8'i",
      "9'u",
      "10'u",
    ];
    for (final (i, end) in ends.indexed) {
      final n = '${i + 1}';
      expect(l.roomLobbyCount(10, n, n), '10 kişiden $end burada, $end hazır');
      expect(l.roomLobbyReady(n), '$end hazır');
      expect(l.roomLobbyCountNoneReady(10, n), startsWith('10 kişiden $end '));
    }
  });
}
