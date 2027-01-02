import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:histoguessr/app/app_router.dart';
import 'package:histoguessr/core/api/models/game_models.dart';
import 'package:histoguessr/core/auth/auth_gateway.dart';
import 'package:histoguessr/core/navigation/open_home.dart';
import 'package:histoguessr/core/providers.dart';
import 'package:histoguessr/core/theme/app_theme.dart';
import 'package:histoguessr/core/widgets/input_modality.dart';
import 'package:histoguessr/features/game_over/game_over_providers.dart';
import 'package:histoguessr/features/guess/guess_providers.dart';
import 'package:histoguessr/features/play_setup/filter_availability.dart';
import 'package:histoguessr/features/play_setup/play_setup_controller.dart';
import 'package:histoguessr/features/play_setup/play_setup_state.dart';
import 'package:histoguessr/features/play_setup/play_setup_storage.dart';
import 'package:histoguessr/l10n/app_localizations.dart';

import 'package:histoguessr/core/captcha/captcha_provider.dart';

import '../../helpers/fake_game_api.dart';
import '../game_over/game_over_test_env.dart' show FakeShareActions;
import '../../helpers/fake_guess_map.dart';
import '../guess/guess_test_app.dart';

/// In-memory [PlaySetupStorage].
class FakePlayStorage implements PlaySetupStorage {
  FakePlayStorage([this.stored]);

  PlaySetup? stored;
  final List<PlaySetup> saves = [];

  @override
  Future<PlaySetup?> load() async => stored;

  @override
  Future<void> save(PlaySetup setup) async {
    stored = setup;
    saves.add(setup);
  }
}

FreeGameCreated createdFree(String id) => FreeGameCreated(
  gameId: id,
  mode: 'free',
  status: 'in_progress',
  roundCount: 5,
  roundTimeLimitSeconds: null,
  filters: const FreeGameFilters(),
  totalScore: 0,
);

DailyGame dailyGame(String id) => DailyGame(
  gameId: id,
  status: 'in_progress',
  dailyDate: '2026-11-18',
  roundCount: 5,
  roundTimeLimitSeconds: 120,
  totalScore: 0,
  roundsPlayed: 0,
  existing: false,
);

/// Router + fakes for the play setup screen at `/oyna` (or `/`, to test the
/// redirect).
class PlayEnv {
  PlayEnv({
    this.locale = const Locale('tr'),
    PlaySetup? saved,
    String initialLocation = AppRoutes.play,
    bool redirectHome = false,
    this.authGateway,
    this.captcha,
    this.countsOptions = false,
  }) : storage = FakePlayStorage(saved) {
    router = buildRouter(
      home: (_) => const Text('home page'),
      gate: (child) => child,
      initialLocation: initialLocation,
      redirectHomeToPlay: redirectHome,
    );
  }

  final Locale locale;

  /// When set, the real auth providers run on this gateway (default: a guest
  /// snapshot is injected).
  final AuthGateway? authGateway;

  /// true: eras and AI with few photos ([FakeGameApi.countFor]) are left out
  /// as on the real page; false: everything is offered, without the counts.
  final bool countsOptions;

  /// When set, replaces the (disabled) CAPTCHA provider.
  final CaptchaProvider? captcha;
  final FakeGameApi api = FakeGameApi();
  final FakePlayStorage storage;
  final FakeClock clock = FakeClock(t0);
  final FakeTicker ticker = FakeTicker();
  final FakeMapProbe probe = FakeMapProbe();
  final FakeShareActions share = FakeShareActions();
  late final GoRouter router;

  /// How often the logo left for the static home page.
  int homeOpened = 0;

  String get path => router.routerDelegate.currentConfiguration.uri.path;

  List<Override> get overrides => [
    ...guessOverrides(
      api: api,
      clock: clock,
      ticker: ticker,
      guestHeader: authGateway == null,
      fakeSession: authGateway == null,
    ),
    if (authGateway != null)
      authGatewayProvider.overrideWithValue(authGateway!),
    if (captcha != null) captchaProvider.overrideWithValue(captcha!),
    openHomeProvider.overrideWithValue(() => homeOpened++),
    if (!countsOptions)
      filterAvailabilityProvider.overrideWith(
        (ref, _) => FilterAvailability.all,
      ),
    playSetupStorageProvider.overrideWithValue(storage),
    shareActionsProvider.overrideWithValue(share),
    siteNameProvider.overrideWithValue('histoguessr.test'),
    guessMapBuilderProvider.overrideWithValue(probe.build),
    guessImageProviderProvider.overrideWithValue(
      (_) => MemoryImage(fakePhotoBytes),
    ),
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

  /// Lets loading futures finish and the (immediate) first count run.
  Future<void> settle(WidgetTester tester, {int ms = 20}) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(Duration(milliseconds: ms));
    }
  }
}
