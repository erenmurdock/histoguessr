import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/app/app_router.dart';
import 'package:histoguessr/core/api/models/game_models.dart';
import 'package:histoguessr/core/auth/auth_gateway.dart';
import 'package:histoguessr/core/navigation/open_home.dart';
import 'package:histoguessr/core/providers.dart';
import 'package:histoguessr/core/theme/app_theme.dart';
import 'package:histoguessr/core/widgets/input_modality.dart';
import 'package:histoguessr/features/game_over/game_over_providers.dart';
import 'package:histoguessr/features/game_over/share_actions.dart';
import 'package:histoguessr/features/guess/guess_providers.dart';
import 'package:histoguessr/features/play_setup/play_setup_controller.dart';
import 'package:histoguessr/features/play_setup/play_setup_state.dart';
import 'package:histoguessr/features/play_setup/play_setup_storage.dart';
import 'package:histoguessr/l10n/app_localizations.dart';

import '../../helpers/fake_game_api.dart';
import '../../helpers/fake_guess_map.dart';
import '../guess/guess_test_app.dart';

class FakeShareActions implements ShareActions {
  final List<String> copied = [];
  final List<Uri> opened = [];
  final List<({Uint8List bytes, String name})> saved = [];
  bool copyFails = false;
  bool openFails = false;

  @override
  Future<void> copyText(String text) async {
    if (copyFails) throw StateError('clipboard denied');
    copied.add(text);
  }

  @override
  Future<bool> openUrl(Uri url) async {
    if (openFails) throw StateError('pop-up blocked');
    opened.add(url);
    return true;
  }

  @override
  Future<bool> savePng(Uint8List bytes, String fileName) async {
    saved.add((bytes: bytes, name: fileName));
    return true;
  }

  /// Files saved through [saveFile] (A7.3 data download).
  final List<({Uint8List bytes, String name, String mime})> files = [];
  bool saveFails = false;

  @override
  Future<bool> saveFile(
    Uint8List bytes,
    String fileName,
    String mimeType,
  ) async {
    if (saveFails) return false;
    files.add((bytes: bytes, name: fileName, mime: mimeType));
    return true;
  }
}

/// The remembered free-play setup ("Yeniden oyna").
class FakeSetupStorage implements PlaySetupStorage {
  PlaySetup? stored;

  @override
  Future<PlaySetup?> load() async => stored;

  @override
  Future<void> save(PlaySetup setup) async => stored = setup;
}

class GameOverEnv {
  GameOverEnv({this.locale = const Locale('tr'), this.authGateway});

  final Locale locale;

  /// When set, the real auth providers run on it (default: guest snapshot).
  final AuthGateway? authGateway;
  final FakeGameApi api = FakeGameApi();
  final FakeClock clock = FakeClock(t0);
  final FakeTicker ticker = FakeTicker();
  final FakeMapProbe probe = FakeMapProbe();
  final FakeShareActions share = FakeShareActions();
  final FakeSetupStorage setups = FakeSetupStorage();
  int homeOpened = 0;
  late final router = buildRouter(
    home: (_) => const SizedBox(),
    gate: (child) => child,
    initialLocation: AppRoutes.game('g1'),
  );

  /// The server says the game is over: `start_round` returns no round.
  void gameIsOver({int total = 27000}) => api.startRounds.add(
    makeStart(
      null,
      game: makeGame(status: 'completed', total: total, played: 5),
    ),
  );

  Widget app() => ProviderScope(
    overrides: [
      ...guessOverrides(
        api: api,
        clock: clock,
        ticker: ticker,
        guestHeader: authGateway == null,
      ),
      if (authGateway != null)
        authGatewayProvider.overrideWithValue(authGateway!),
      guessMapBuilderProvider.overrideWithValue(probe.build),
      guessImageProviderProvider.overrideWithValue(
        (_) => MemoryImage(fakePhotoBytes),
      ),
      openHomeProvider.overrideWithValue(() => homeOpened++),
      playSetupStorageProvider.overrideWithValue(setups),
      shareActionsProvider.overrideWithValue(share),
      siteNameProvider.overrideWithValue('histoguessr.test'),
    ],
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
    Size size = const Size(1440, 1400),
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
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }
}

FreeGameCreated createdGame(String id) => FreeGameCreated(
  gameId: id,
  mode: 'free',
  status: 'in_progress',
  roundCount: 5,
  roundTimeLimitSeconds: null,
  filters: const FreeGameFilters(),
  totalScore: 0,
);
