import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:histoguessr/app/app_router.dart';
import 'package:histoguessr/core/navigation/open_home.dart';
import 'package:histoguessr/core/providers.dart';
import 'package:histoguessr/core/storage/image_url_builder.dart';
import 'package:histoguessr/core/theme/app_theme.dart';
import 'package:histoguessr/core/widgets/input_modality.dart';
import 'package:histoguessr/features/game_over/game_over_providers.dart';
import 'package:histoguessr/features/guess/guess_providers.dart';
import 'package:histoguessr/features/play_setup/filter_availability.dart';
import 'package:histoguessr/features/play_setup/play_setup_controller.dart';
import 'package:histoguessr/features/room/room_identity_storage.dart';
import 'package:histoguessr/features/room/room_link.dart';
import 'package:histoguessr/l10n/app_localizations.dart';

import '../../helpers/fake_auth_gateway.dart';
import '../../helpers/fake_game_api.dart';
import '../../helpers/fake_guess_map.dart';
import '../../helpers/fake_room_server.dart';
import '../game_over/game_over_test_env.dart' show FakeShareActions;

class FakeRoomIdentityStorage implements RoomIdentityStorage {
  FakeRoomIdentityStorage([this.stored = RoomIdentity.none]);

  RoomIdentity stored;

  @override
  Future<RoomIdentity> load() async => stored;

  @override
  Future<void> save(RoomIdentity identity) async => stored = identity;
}

/// The room pages of [user] in the real router, on the fake room server.
/// Room time stands still except in [run].
class RoomEnv {
  RoomEnv({
    this.user = 'me',
    String location = '/oda/ABC234',
    bool guest = true,
    this.locale = const Locale('tr'),
    RoomIdentity identity = RoomIdentity.none,
    this.reduceMotion = false,
    this.countsOptions = false,
    RoomWorld? world,
  }) : world = world ?? RoomWorld(),
       identity = FakeRoomIdentityStorage(identity),
       router = buildRouter(
         home: (_) => const Text('home page'),
         gate: (child) => child,
         initialLocation: location,
       ) {
    client = this.world.open(
      user,
      page: true,
      auth: FakeAuthGateway(
        userId: user,
        anonymous: guest,
        email: guest ? null : 'ada@example.test',
      ),
    );
    this.world.server.people[user] = (
      name: guest ? 'Kâşif 4821' : 'Ada Lovelace',
      avatarId: 5,
      guest: guest,
    );
    api.myProfile = makeMyProfile(
      displayName: guest ? 'Kâşif 4821' : 'Ada Lovelace',
      avatarId: 5,
    );
  }

  final String user;
  final Locale locale;
  final bool reduceMotion;

  /// true: eras and AI with few photos are left out as on the real page.
  final bool countsOptions;
  final FakeRoomIdentityStorage identity;
  final GoRouter router;

  /// The same person's page after a reload: the same room, nothing else kept.
  factory RoomEnv.again(RoomEnv before) => RoomEnv(
    user: before.user,
    locale: before.locale,
    identity: before.identity.stored,
    world: before.world,
  );

  final RoomWorld world;
  late final RoomClient client;
  final FakeGameApi api = FakeGameApi();
  final FakeShareActions share = FakeShareActions();
  final FakeMapProbe map = FakeMapProbe();
  int homeOpened = 0;

  FakeRoomServer get server => world.server;
  String get path => router.routerDelegate.currentConfiguration.uri.path;

  Widget app() => ProviderScope(
    overrides: [
      ...client.overrides,
      gameApiProvider.overrideWithValue(api),
      openHomeProvider.overrideWithValue(() => homeOpened++),
      if (!countsOptions)
        filterAvailabilityProvider.overrideWith(
          (ref, _) => FilterAvailability.all,
        ),
      shareActionsProvider.overrideWithValue(share),
      guessMapBuilderProvider.overrideWithValue(map.build),
      guessImageProviderProvider.overrideWithValue(
        (_) => const AssetImage('assets/photos/berlin-800.webp'),
      ),
      imageUrlBuilderProvider.overrideWithValue(
        ImageUrlBuilder('https://img.example.test'),
      ),
      roomIdentityStorageProvider.overrideWithValue(identity),
      roomLinkBaseProvider.overrideWithValue(Uri.parse('https://pastpin.app')),
      countDebounceProvider.overrideWithValue(Duration.zero),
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
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
        child: child!,
      ),
      routerConfig: router,
    ),
  );

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(1536, 730),
  }) async {
    InputModality.reset();
    world.settle = () => tester.pump(const Duration(milliseconds: 1));
    await resize(tester, size);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app());
    client.container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
      listen: false,
    );
    await run(tester);
  }

  Future<void> resize(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
  }

  /// Room time goes on; then the page settles (its own animations).
  Future<void> run(
    WidgetTester tester, [
    Duration time = const Duration(milliseconds: 400),
  ]) async {
    await world.run(time);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
  }

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what);
    await tester.pump();
    await tester.tap(what);
    await run(tester);
  }

  /// People who are in the room besides the owner (seat 1).
  void fill(int count, {List<String> names = const []}) {
    for (var i = 0; i < count; i++) {
      server.enter(
        'p$i',
        name: i < names.length ? names[i] : 'Oyuncu $i',
        avatarId: i % 12 + 1,
        guest: i.isOdd,
        ready: i.isEven,
      );
    }
  }
}

Finder key(String value) => find.byKey(ValueKey(value));
