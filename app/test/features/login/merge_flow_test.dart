import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/merge_models.dart';
import 'package:histoguessr/core/auth/auth_gateway.dart';
import 'package:histoguessr/core/auth/login_intent_storage.dart';
import 'package:histoguessr/core/auth/merge_ticket_storage.dart';
import 'package:histoguessr/core/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../helpers/fake_auth_gateway.dart';
import '../../helpers/fake_game_api.dart';
import 'login_test_env.dart';

const _perm = AuthSnapshot(userId: 'perm-user-0009', isAnonymous: false);

LoginEnv callbackEnv({
  FakeAuthGateway? gateway,
  String query = '?code=SECRET-CODE-123',
}) => LoginEnv(
  gateway: gateway,
  initialLocation: '/giris/donus$query',
  callback: Uri.parse('https://site.test/giris/donus$query'),
);

Future<void> seed(LoginIntent intent, String returnTo) =>
    const LoginIntentStorage().save(
      LoginIntentRecord(intent: intent, returnTo: returnTo),
    );

Future<void> storeTicket({DateTime? at}) => const MergeTicketStorage().save(
  MergeTicket(token: FakeGameApi.ticketToken, createdAt: at ?? DateTime.now()),
);

/// Merge-related calls only (the stand-in pages make their own calls).
List<String> mergeCalls(LoginEnv env) => [
  for (final c in env.api.calls)
    if (c == 'countOwnGames' || c.contains('MergeTicket')) c,
];

const _movedTr = 'Misafir oyunlarından 2 tanesi hesabına aktarıldı.';
const _failedTr = 'Misafir oyunları aktarılamadı.';

FakeAuthGateway conflictGateway() => FakeAuthGateway()
  ..failures['exchange'] = sb.AuthException(
    'x',
    statusCode: 'identity_already_exists',
    code: 'server_error',
  );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('taking the ticket (A7.2)', () {
    testWidgets(
      'Google conflict "Bu hesapla giriş yap": ticket before sign-in',
      (tester) async {
        final gw = conflictGateway();
        final env = callbackEnv(gateway: gw, query: '?error=server_error');
        final seenCalls = <String>[];
        env.api.onCreateTicket = () => seenCalls.addAll(gw.calls);
        await seed(LoginIntent.link, '/gunluk');
        await env.open(tester);
        await tester.tap(find.text('Bu hesapla giriş yap'));
        await env.settle(tester);
        expect(env.api.calls, ['countOwnGames', 'createMergeTicket']);
        expect(seenCalls, isNot(contains('startGoogleSignIn')));
        expect(gw.calls.last, 'startGoogleSignIn');
        expect(await takeTicketToken(), FakeGameApi.ticketToken);
      },
    );

    testWidgets('a guest who never played gets no ticket', (tester) async {
      final gw = conflictGateway();
      final env = callbackEnv(gateway: gw, query: '?error=server_error');
      env.api.ownGames = 0;
      await seed(LoginIntent.link, '/gunluk');
      await env.open(tester);
      await tester.tap(find.text('Bu hesapla giriş yap'));
      await env.settle(tester);
      expect(env.api.calls, ['countOwnGames']);
      expect(await takeTicketToken(), isNull);
      expect(gw.calls.last, 'startGoogleSignIn');
    });

    testWidgets('a failing ticket call does not block the sign-in', (
      tester,
    ) async {
      final gw = conflictGateway();
      final env = callbackEnv(gateway: gw, query: '?error=server_error');
      env.api.ticketResults.add(const TooManyTickets());
      await seed(LoginIntent.link, '/gunluk');
      await env.open(tester);
      await tester.tap(find.text('Bu hesapla giriş yap'));
      await env.settle(tester);
      expect(gw.calls.last, 'startGoogleSignIn');
      expect(await takeTicketToken(), isNull);
    });

    testWidgets('a successful Google link (no conflict) takes no ticket', (
      tester,
    ) async {
      final gw = FakeAuthGateway()
        ..afterExchange = const AuthSnapshot(
          userId: 'guest-user-0001',
          isAnonymous: false,
        );
      final env = callbackEnv(gateway: gw);
      await seed(LoginIntent.link, '/oyna');
      await env.open(tester);
      expect(mergeCalls(env), isEmpty);
      expect(await takeTicketToken(), isNull);
    });

    testWidgets('e-mail fallback: ticket BEFORE the sign-in mail', (
      tester,
    ) async {
      final gw = FakeAuthGateway()..registered.add('ada@example.com');
      final env = LoginEnv(gateway: gw);
      var otpBeforeTicket = true;
      env.api.onCreateTicket = () =>
          otpBeforeTicket = gw.calls.any((c) => c.startsWith('otp:'));
      await env.open(tester);
      await tester.enterText(find.byType(TextField), 'ada@example.com');
      await tester.tap(find.text('Giriş bağlantısı gönder'));
      await env.settle(tester);
      expect(env.api.calls, ['countOwnGames', 'createMergeTicket']);
      expect(otpBeforeTicket, isFalse);
      expect(gw.calls.any((c) => c.startsWith('otp:')), isTrue);
      expect(await takeTicketToken(), FakeGameApi.ticketToken);
    });

    testWidgets('e-mail link for a new address takes no ticket', (
      tester,
    ) async {
      final env = LoginEnv();
      await env.open(tester);
      await tester.enterText(find.byType(TextField), 'new@example.com');
      await tester.tap(find.text('Giriş bağlantısı gönder'));
      await env.settle(tester);
      expect(mergeCalls(env), isEmpty);
      expect(await takeTicketToken(), isNull);
    });

    testWidgets('a failing ticket does not block the fallback mail', (
      tester,
    ) async {
      final gw = FakeAuthGateway()..registered.add('ada@example.com');
      final env = LoginEnv(gateway: gw);
      env.api.ownGames = const NetworkError();
      await env.open(tester);
      await tester.enterText(find.byType(TextField), 'ada@example.com');
      await tester.tap(find.text('Giriş bağlantısı gönder'));
      await env.settle(tester);
      expect(gw.calls.any((c) => c.startsWith('otp:')), isTrue);
      expect(find.text('Bağlantı gönderildi'), findsOneWidget);
    });
  });

  group('using the ticket after sign-in (A7.2)', () {
    testWidgets('claims once, deletes the ticket, reports the result', (
      tester,
    ) async {
      final gw = FakeAuthGateway()..afterExchange = _perm;
      final env = callbackEnv(gateway: gw);
      await seed(LoginIntent.signIn, '/oyna');
      await storeTicket();
      await env.open(tester);
      expect(env.api.claimedTokens, [FakeGameApi.ticketToken]);
      expect(await takeTicketToken(), isNull);
      expect(find.text(_movedTr), findsOneWidget);
      expect(find.textContaining('günlük oyun aktarılmadı'), findsNothing);
      // The ticket never reaches the address bar.
      expect(env.uri.toString().contains(FakeGameApi.ticketToken), isFalse);
      expect(env.path, '/oyna');
    });

    testWidgets('skipped daily dates are reported', (tester) async {
      final gw = FakeAuthGateway()..afterExchange = _perm;
      final env = callbackEnv(gateway: gw);
      env.api.claimResults.add(
        const MergeResult(movedGames: 1, skippedDailyDates: ['2026-11-19']),
      );
      await seed(LoginIntent.signIn, '/oyna');
      await storeTicket();
      await env.open(tester);
      expect(
        find.text(
          'Misafir oyunlarından 1 tanesi hesabına aktarıldı. '
          'Aynı güne ait günlük oyun aktarılmadı.',
        ),
        findsOneWidget,
      );
    });

    for (final error in <GameError>[
      const TicketInvalid(),
      const NetworkError(),
      const NotPermanent(),
    ]) {
      testWidgets(
        '${error.code}: ticket deleted, generic failure, sign-in ok',
        (tester) async {
          final gw = FakeAuthGateway()..afterExchange = _perm;
          final env = callbackEnv(gateway: gw);
          env.api.claimResults.add(error);
          await seed(LoginIntent.signIn, '/oyna');
          await storeTicket();
          await env.open(tester);
          expect(env.api.claimedTokens, hasLength(1));
          expect(await takeTicketToken(), isNull);
          expect(find.text(_failedTr), findsOneWidget);
          expect(env.path, '/oyna');
        },
      );
    }

    testWidgets('no ticket: nothing is claimed, no message', (tester) async {
      final gw = FakeAuthGateway()..afterExchange = _perm;
      final env = callbackEnv(gateway: gw);
      await seed(LoginIntent.signIn, '/oyna');
      await env.open(tester);
      expect(mergeCalls(env), isEmpty);
      expect(find.textContaining('Misafir oyunlarından'), findsNothing);
      expect(find.text(_failedTr), findsNothing);
    });

    testWidgets('same-user conversion (link) never claims; ticket dropped', (
      tester,
    ) async {
      final gw = FakeAuthGateway()..afterExchange = _perm;
      final env = callbackEnv(gateway: gw);
      await seed(LoginIntent.link, '/oyna');
      await storeTicket();
      await env.open(tester);
      expect(env.api.claimedTokens, isEmpty);
      expect(await takeTicketToken(), isNull);
      expect(find.textContaining('Misafir oyunlarından'), findsNothing);
      expect(find.text(_failedTr), findsNothing);
    });

    testWidgets('a failed sign-in does not claim', (tester) async {
      final gw = FakeAuthGateway()
        ..failures['exchange'] = sb.AuthException('x', code: 'otp_expired');
      final env = callbackEnv(gateway: gw);
      await seed(LoginIntent.signIn, '/oyna');
      await storeTicket();
      await env.open(tester);
      expect(env.api.claimedTokens, isEmpty);
    });

    testWidgets('a ticket older than 30 minutes is not used', (tester) async {
      final gw = FakeAuthGateway()..afterExchange = _perm;
      final env = callbackEnv(gateway: gw);
      await seed(LoginIntent.signIn, '/oyna');
      await storeTicket(
        at: DateTime.now().subtract(const Duration(minutes: 31)),
      );
      await env.open(tester);
      expect(env.api.claimedTokens, isEmpty);
      expect(await takeTicketToken(), isNull);
    });
  });

  group('secrecy of the token', () {
    test('toString and error objects never contain it', () {
      final t = MergeTicket(
        token: FakeGameApi.ticketToken,
        createdAt: DateTime.now(),
      );
      expect(t.toString().contains(FakeGameApi.ticketToken), isFalse);
      for (final e in <GameError>[
        const TicketInvalid(),
        const TooManyTickets(),
        const NotPermanent(),
        const NotAnonymous(),
      ]) {
        expect(e.toString().contains(FakeGameApi.ticketToken), isFalse);
      }
    });

    testWidgets('stored intent, address bar and gateway calls hold no token', (
      tester,
    ) async {
      final gw = conflictGateway();
      final env = callbackEnv(gateway: gw, query: '?error=server_error');
      await seed(LoginIntent.link, '/gunluk');
      await env.open(tester);
      await tester.tap(find.text('Bu hesapla giriş yap'));
      await env.settle(tester);
      final record = await takeIntent();
      expect(record.returnTo.contains(FakeGameApi.ticketToken), isFalse);
      expect(env.uri.toString().contains(FakeGameApi.ticketToken), isFalse);
      expect(gw.calls.any((c) => c.contains(FakeGameApi.ticketToken)), isFalse);
    });
  });

  group('signing out drops the ticket', () {
    test('signOutToGuest clears a stored ticket', () async {
      final gw = FakeAuthGateway(anonymous: false, email: 'a@b.co');
      await storeTicket();
      final container = ProviderContainer(
        overrides: [authGatewayProvider.overrideWithValue(gw)],
      );
      addTearDown(container.dispose);
      await container.read(authServiceProvider).signOutToGuest();
      expect(await takeTicketToken(), isNull);
    });
  });
}
