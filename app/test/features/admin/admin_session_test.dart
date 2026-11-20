import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/admin_models.dart';
import 'package:histoguessr/core/auth/auth_gateway.dart';
import 'package:histoguessr/core/providers.dart';
import 'package:histoguessr/features/admin/admin_providers.dart';

import '../../helpers/fake_auth_gateway.dart';
import '../../helpers/fake_game_api.dart';

const AdminStatus _admin = AdminStatus(
  isAdmin: true,
  mfaEnrolled: true,
  aal: 'aal2',
);

/// A8.1b: admin data belongs to ONE user; sign-out or another account must
/// never see it, not even for a moment while the next answer loads.
void main() {
  late FakeAuthGateway gw;
  late FakeGameApi api;
  late ProviderContainer container;
  late List<AsyncValue<AdminStatus>> seen;

  AuthSnapshot account(String id) =>
      AuthSnapshot(userId: id, isAnonymous: false, email: '$id@example.com');

  Future<void> settle() async {
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
      await container.pump();
    }
  }

  setUp(() {
    gw = FakeAuthGateway(userId: 'admin-a', anonymous: false);
    api = FakeGameApi()..adminStatus = _admin;
    container = ProviderContainer(
      overrides: [
        authGatewayProvider.overrideWithValue(gw),
        gameApiProvider.overrideWithValue(api),
      ],
    );
    addTearDown(container.dispose);
    seen = [];
    container.listen<AsyncValue<AdminStatus>>(
      currentAdminStatusProvider,
      (_, next) => seen.add(next),
      fireImmediately: true,
    );
  });

  test('a permanent admin account is read once', () async {
    await settle();
    final v = container.read(currentAdminStatusProvider);
    expect(v.value?.isAdmin, isTrue);
    expect(api.adminStatusCalls, 1);
  });

  test('guests and signed-out users make NO admin request', () async {
    await settle(); // the stream subscription is up
    gw.set(const AuthSnapshot(userId: 'guest-1', isAnonymous: true));
    await settle();
    expect(container.read(currentAdminStatusProvider).value, AdminStatus.none);
    gw.set(null);
    await settle();
    expect(container.read(currentAdminStatusProvider).value, AdminStatus.none);
    // The one call is the admin's own, before the switch.
    expect(api.adminStatusCalls, lessThanOrEqualTo(1));
    final after = api.adminStatusCalls;
    gw.set(const AuthSnapshot(userId: 'guest-2', isAnonymous: true));
    await settle();
    expect(api.adminStatusCalls, after);
  });

  test('sign-out: the admin value is gone at once and stays gone', () async {
    await settle();
    expect(container.read(currentAdminStatusProvider).value?.isAdmin, isTrue);
    seen.clear();

    gw.set(null); // signed out
    await settle();

    expect(seen, isNotEmpty);
    expect(
      seen.where((v) => v.value?.isAdmin ?? false),
      isEmpty,
      reason: 'no emission after sign-out may carry the admin value',
    );
    expect(container.read(currentAdminStatusProvider).value, AdminStatus.none);
    // The old user's instance is dropped, not kept for later.
    expect(container.read(adminStatusProvider('admin-a').exists), isFalse);
  });

  test('another account: no moment shows the previous admin status', () async {
    await settle();
    expect(container.read(currentAdminStatusProvider).value?.isAdmin, isTrue);
    seen.clear();

    // Account B is an ordinary player; its answer is slow.
    api.adminStatus = AdminStatus.none;
    api.adminStatusGate = Completer<void>();
    gw.set(account('player-b'));
    await settle();

    // While B's answer is pending: loading, and NOT A's value.
    final during = container.read(currentAdminStatusProvider);
    expect(during.isLoading, isTrue);
    expect(during.hasValue, isFalse, reason: 'no previous (A) value is kept');
    expect(seen.where((v) => v.value?.isAdmin ?? false), isEmpty);

    api.adminStatusGate!.complete();
    await settle();
    final done = container.read(currentAdminStatusProvider);
    expect(done.value?.isAdmin, isFalse);
    expect(seen.where((v) => v.value?.isAdmin ?? false), isEmpty);
    expect(api.adminStatusCalls, 2);
  });

  test('the image list of one user is not served to the next', () async {
    // Listen so the autoDispose list stays alive like a screen would.
    final sub = container.listen(
      adminImagesProvider((
        userId: 'admin-a',
        offset: 0,
        status: null,
        kind: null,
        query: '',
      )),
      (_, _) {},
    );
    await settle();
    expect(sub.read().value?.items, isNotEmpty);
    expect(api.adminImageRequests, hasLength(1));
    sub.close();

    gw.set(account('player-b'));
    await settle();
    // Nothing is left of A's page.
    expect(
      container.read(
        adminImagesProvider((
          userId: 'admin-a',
          offset: 0,
          status: null,
          kind: null,
          query: '',
        )).exists,
      ),
      isFalse,
    );
    // B asks for its own page: a new request (it would be refused by the
    // server; here the fake answers, but it is a fresh instance).
    final b = container.listen(
      adminImagesProvider((
        userId: 'player-b',
        offset: 0,
        status: null,
        kind: null,
        query: '',
      )),
      (_, _) {},
    );
    await settle();
    expect(api.adminImageRequests, hasLength(2));
    b.close();
  });

  test('same user, new assurance level: invalidate reads it again', () async {
    api.adminStatus = const AdminStatus(
      isAdmin: true,
      mfaEnrolled: true,
      aal: 'aal1',
    );
    container.invalidate(adminStatusProvider);
    await settle();
    expect(container.read(currentAdminStatusProvider).value?.isAal2, isFalse);

    api.adminStatus = _admin; // the MFA step happened
    container.invalidate(adminStatusProvider);
    await settle();
    expect(container.read(currentAdminStatusProvider).value?.isAal2, isTrue);
    expect(api.adminStatusCalls, greaterThanOrEqualTo(2));
  });

  test('a failed status read is an error, not an admin', () async {
    api.adminStatus = const NetworkError();
    container.invalidate(adminStatusProvider);
    await settle();
    final v = container.read(currentAdminStatusProvider);
    expect(v.hasError, isTrue);
    expect(v.value?.isAdmin ?? false, isFalse);
  });
}
