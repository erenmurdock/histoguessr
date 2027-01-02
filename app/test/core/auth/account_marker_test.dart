// R1: the mark that lets the static home page say "Profil" to an account.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/app/supabase_gate.dart';
import 'package:histoguessr/core/auth/account_marker.dart';
import 'package:histoguessr/core/auth/auth_gateway.dart';
import 'package:histoguessr/core/auth/auth_service.dart';
import 'package:histoguessr/core/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_auth_gateway.dart';

const _account = AuthSnapshot(
  userId: 'user-0001',
  isAnonymous: false,
  email: 'ada@example.test',
  name: 'Ada',
);
const _guest = AuthSnapshot(userId: 'guest-0001', isAnonymous: true);

Future<Object?> _mark() async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.get(AccountMarker.key);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'an account leaves only "true"; a guest or nobody takes it away',
    () async {
      const marker = AccountMarker();
      await marker.sync(_account);
      expect(await _mark(), true);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), {AccountMarker.key}, reason: 'nothing else');
      await marker.sync(_guest);
      expect(await _mark(), isNull);
      await marker.sync(_account);
      await marker.sync(null);
      expect(await _mark(), isNull);
    },
  );

  test('the name is the one landing/account.js reads', () {
    expect(AccountMarker.key, 'histoguessr.account.v1');
  });

  test('sign-out and a deleted account (the same step) remove it, even when '
      'no new guest session can be made', () async {
    SharedPreferences.setMockInitialValues({AccountMarker.key: true});
    final gw = FakeAuthGateway(anonymous: false)
      ..failures['signInAnonymously'] = Exception('offline');
    try {
      await AuthService(gw).signOutToGuest();
    } on Object {
      // Not what is tested.
    }
    await pumpEventQueue();
    expect(await _mark(), isNull);
  });

  testWidgets('the pages follow the session', (tester) async {
    SharedPreferences.setMockInitialValues({AccountMarker.key: true});
    final gw = FakeAuthGateway();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authGatewayProvider.overrideWithValue(gw)],
        child: const AccountMarkSync(child: SizedBox()),
      ),
    );
    await tester.pumpAndSettle();
    expect(await _mark(), isNull, reason: 'a stale mark goes');
    gw.set(_account);
    await tester.pumpAndSettle();
    expect(await _mark(), true);
    gw.set(null);
    await tester.pumpAndSettle();
    expect(await _mark(), isNull);
  });

  testWidgets('an unknown session changes nothing', (tester) async {
    SharedPreferences.setMockInitialValues({AccountMarker.key: true});
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          authSnapshotProvider.overrideWith(
            (ref) => Stream<AuthSnapshot?>.error(Exception('x')),
          ),
        ],
        child: const AccountMarkSync(child: SizedBox()),
      ),
    );
    await tester.pumpAndSettle();
    expect(await _mark(), true);
  });
}
