import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/app/app_router.dart';
import 'package:histoguessr/core/captcha/captcha_provider.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/widgets/game_skeleton.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../features/play_setup/play_setup_test_env.dart';
import '../helpers/fake_auth_gateway.dart';
import '../helpers/fake_captcha_provider.dart';
import '../helpers/fake_game_api.dart';

/// Every guarded route opens an anonymous session before its first data
/// request; failures show a plain message; an existing session is reused.
void main() {
  final routes = <String>[
    AppRoutes.play,
    AppRoutes.daily,
    AppRoutes.game('g1'),
    AppRoutes.login,
  ];

  PlayEnv envFor(String route, FakeAuthGateway gw) {
    final env = PlayEnv(initialLocation: route, authGateway: gw);
    env.api.dailyStatuses.add(makeDailyStatus());
    env.api.startRounds.add(makeStart(makeRound()));
    return env;
  }

  for (final route in routes) {
    group(route, () {
      testWidgets('no session: one anonymous sign-in, data only afterwards', (
        tester,
      ) async {
        final gw = FakeAuthGateway(userId: null)
          ..anonymousGate = Completer<void>();
        final env = envFor(route, gw);
        await env.open(tester);
        // Sign-in is pending, nothing requested: a spinner; the game page
        // already shows its dark film skeleton (A12.4b).
        expect(gw.calls, ['signInAnonymously']);
        expect(env.api.calls, isEmpty);
        final waiting = route == AppRoutes.game('g1')
            ? find.byType(GameSkeleton)
            : find.byType(CircularProgressIndicator);
        expect(waiting, findsOneWidget);
        if (route == AppRoutes.game('g1')) {
          expect(find.byType(CircularProgressIndicator), findsNothing);
          expect(
            tester.widget<Scaffold>(find.byType(Scaffold).last).backgroundColor,
            AppColors.film,
          );
        }

        gw.anonymousGate!.complete();
        await env.settle(tester);
        expect(gw.count('signInAnonymously'), 1);
        expect(waiting, findsNothing);
        if (route != AppRoutes.login) expect(env.api.calls, isNotEmpty);
      });

      testWidgets('429: message page, no data request, no auto retry', (
        tester,
      ) async {
        final gw = FakeAuthGateway(userId: null)
          ..failures['signInAnonymously'] = sb.AuthException(
            'SECRET raw text',
            statusCode: '429',
            code: 'over_request_rate_limit',
          );
        final env = envFor(route, gw);
        await env.open(tester);
        await env.settle(tester);
        await tester.pump(const Duration(seconds: 5));
        expect(
          find.text('Bağlantı kurulamadı. Biraz sonra tekrar dene.'),
          findsOneWidget,
        );
        expect(find.text('Tekrar dene'), findsOneWidget);
        expect(find.textContaining('SECRET'), findsNothing);
        expect(env.api.calls, isEmpty);
        expect(gw.count('signInAnonymously'), 1);
      });

      testWidgets('"Tekrar dene" signs in again and then loads', (
        tester,
      ) async {
        final gw = FakeAuthGateway(userId: null)
          ..failures['signInAnonymously'] = sb.AuthException(
            'x',
            statusCode: '429',
            code: 'over_request_rate_limit',
          );
        final env = envFor(route, gw);
        await env.open(tester);
        expect(find.text('Tekrar dene'), findsOneWidget);

        gw.failures.clear();
        await tester.tap(find.text('Tekrar dene'));
        await env.settle(tester);
        expect(gw.count('signInAnonymously'), 2);
        expect(find.text('Tekrar dene'), findsNothing);
        if (route != AppRoutes.login) expect(env.api.calls, isNotEmpty);
      });

      testWidgets('existing session: no anonymous sign-in', (tester) async {
        final gw = FakeAuthGateway();
        final env = envFor(route, gw);
        await env.open(tester);
        expect(gw.calls, isNot(contains('signInAnonymously')));
      });
    });
  }

  testWidgets('network failure gives the same plain message', (tester) async {
    final gw = FakeAuthGateway(userId: null)
      ..failures['signInAnonymously'] = TimeoutException('t');
    final env = envFor(AppRoutes.play, gw);
    await env.open(tester);
    expect(
      find.text('Bağlantı kurulamadı. Biraz sonra tekrar dene.'),
      findsOneWidget,
    );
    expect(env.api.calls, isEmpty);
  });

  testWidgets('the redirect page does not need a session first', (
    tester,
  ) async {
    final gw = FakeAuthGateway(userId: null);
    final env = PlayEnv(
      initialLocation: AppRoutes.loginCallback,
      authGateway: gw,
    );
    await env.open(tester);
    expect(gw.calls, isNot(contains('signInAnonymously')));
  });

  group('CAPTCHA (A7.1b)', () {
    testWidgets('first visit: token, then sign-in, then data', (tester) async {
      final gw = FakeAuthGateway(userId: null);
      final captcha = FakeCaptchaProvider();
      final env = PlayEnv(authGateway: gw, captcha: captcha);
      env.api.dailyStatuses.add(makeDailyStatus());
      await env.open(tester);
      await env.settle(tester);
      expect(captcha.actions, ['anonymous_signin']);
      expect(gw.anonymousTokens, ['t1']);
      expect(env.api.calls, isNotEmpty);
    });

    testWidgets('token failure: message, no sign-in, no data; retry works', (
      tester,
    ) async {
      final gw = FakeAuthGateway(userId: null);
      final captcha = FakeCaptchaProvider(
        failure: const CaptchaException(CaptchaFailure.failed),
      );
      final env = PlayEnv(authGateway: gw, captcha: captcha);
      env.api.dailyStatuses.add(makeDailyStatus());
      await env.open(tester);
      await env.settle(tester);
      expect(
        find.text(
          'Güvenlik doğrulaması tamamlanamadı. Sayfayı yenileyip tekrar dene.',
        ),
        findsOneWidget,
      );
      expect(gw.calls, isEmpty);
      expect(env.api.calls, isEmpty);

      captcha.failure = null;
      await tester.tap(find.text('Tekrar dene'));
      await env.settle(tester);
      expect(gw.anonymousTokens, ['t1']);
      expect(find.text('Tekrar dene'), findsNothing);
    });

    testWidgets('blocked script gets its own hint', (tester) async {
      final gw = FakeAuthGateway(userId: null);
      final captcha = FakeCaptchaProvider(
        failure: const CaptchaException(CaptchaFailure.scriptLoad),
      );
      final env = PlayEnv(authGateway: gw, captcha: captcha);
      await env.open(tester);
      await env.settle(tester);
      expect(find.textContaining('engelleyici'), findsOneWidget);
      expect(gw.calls, isEmpty);
    });
  });
}
