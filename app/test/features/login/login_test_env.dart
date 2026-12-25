import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:go_router/go_router.dart';
import 'package:histoguessr/app/app_router.dart';
import 'package:histoguessr/core/auth/auth_gateway.dart';
import 'package:histoguessr/core/auth/login_intent_storage.dart';
import 'package:histoguessr/core/auth/merge_ticket_storage.dart';
import 'package:histoguessr/core/auth/pending_code_storage.dart';
import 'package:histoguessr/core/auth/session_store_stub.dart';
import 'package:histoguessr/core/providers.dart';
import 'package:histoguessr/core/theme/app_theme.dart';
import 'package:histoguessr/core/widgets/input_modality.dart';
import 'package:histoguessr/features/guess/guess_providers.dart';
import 'package:histoguessr/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_auth_gateway.dart';
import '../../helpers/fake_game_api.dart';

import 'package:histoguessr/features/game_over/game_over_providers.dart';

import '../game_over/game_over_test_env.dart' show FakeShareActions;

/// Router + fake gateway for the login pages. The gateway is real-shaped
/// (guest by default); `play`/`daily`/`game` pages are simple stand-ins.
class LoginEnv {
  LoginEnv({
    FakeAuthGateway? gateway,
    String initialLocation = '${AppRoutes.login}?donus=/gunluk',
    Uri? callback,
    this.locale = const Locale('tr'),
    MemorySessionStore? tab,
    DateTime? now,
  }) : gateway = gateway ?? FakeAuthGateway(),
       tab = tab ?? MemorySessionStore(),
       clock = FakeClock(now ?? t0),
       callback = callback ?? Uri.parse('https://site.test/giris/donus') {
    SharedPreferences.setMockInitialValues({});
    router = buildRouter(
      home: (_) => const Text('home page'),
      gate: (child) => child,
      initialLocation: initialLocation,
    );
  }

  final FakeAuthGateway gateway;
  final Uri callback;
  final Locale locale;
  final FakeGameApi api = FakeGameApi();

  /// The tab's sessionStorage; pass it on to a second env for a reload.
  final MemorySessionStore tab;
  final FakeClock clock;
  final FakeShareActions share = FakeShareActions();
  final FakeTicker ticker = FakeTicker();
  late final GoRouter router;

  String get path => router.routerDelegate.currentConfiguration.uri.path;
  Uri get uri => router.routerDelegate.currentConfiguration.uri;

  List<Override> get overrides => [
    authGatewayProvider.overrideWithValue(gateway),
    shareActionsProvider.overrideWithValue(share),
    pendingCodeStorageProvider.overrideWithValue(PendingCodeStorage(tab)),
    gameApiProvider.overrideWithValue(api),
    clockProvider.overrideWithValue(clock.call),
    tickSchedulerProvider.overrideWithValue(ticker.scheduler),
    authRedirectUrlProvider.overrideWithValue('https://site.test/giris/donus'),
    callbackUriProvider.overrideWithValue(callback),
  ];

  Widget app() => ProviderScope(
    overrides: overrides,
    child: MaterialApp.router(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      routerConfig: router,
    ),
  );

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(1440, 900),
  }) async {
    InputModality.reset();
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app());
    await settle(tester);
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }
}

/// A permanent (e-mail) account.
AuthSnapshot permanent({String id = 'perm-user-0001'}) =>
    AuthSnapshot(userId: id, isAnonymous: false, email: 'eren@example.com');

/// Reads the stored return path / intent the way the callback page does.
Future<LoginIntentRecord> takeIntent() => const LoginIntentStorage().take();

/// Reads (and removes) the stored merge ticket token; null when none.
Future<String?> takeTicketToken() async =>
    (await const MergeTicketStorage().take(DateTime.now()))?.token;
