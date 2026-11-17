import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/game_models.dart';
import 'package:histoguessr/core/providers.dart';
import 'package:histoguessr/features/play_setup/play_setup_controller.dart';
import 'package:histoguessr/features/play_setup/play_setup_state.dart';

import '../../helpers/fake_game_api.dart';
import 'play_setup_test_env.dart';

class _Rig {
  _Rig({PlaySetup? saved}) : storage = FakePlayStorage(saved) {
    container = ProviderContainer(
      overrides: [
        gameApiProvider.overrideWithValue(api),
        playSetupStorageProvider.overrideWithValue(storage),
      ],
    );
    // Keep the autoDispose provider alive for the whole test.
    sub = container.listen(playSetupControllerProvider, (_, _) {});
  }

  final FakeGameApi api = FakeGameApi();
  final FakePlayStorage storage;
  late final ProviderContainer container;
  late final ProviderSubscription<PlaySetupState> sub;

  PlaySetupState get state => sub.read();
  PlaySetupController get ctrl =>
      container.read(playSetupControllerProvider.notifier);

  Future<void> pump(WidgetTester t, [int ms = 20]) async {
    await t.pump(Duration(milliseconds: ms));
    await t.pump(Duration(milliseconds: ms));
  }

  Future<void> loaded(WidgetTester t) async {
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 5));
    }
  }

  void close() => container.dispose();
}

void main() {
  testWidgets('loads the lists and the saved setup, then counts at once', (
    tester,
  ) async {
    final rig = _Rig(
      saved: const PlaySetup(
        eraIds: ['medieval', 'gone'],
        regionId: 'europe',
        kind: PlayKind.real,
        time: PlayTime.oneMinute,
      ),
    );
    addTearDown(rig.close);
    expect(rig.state.ready, isFalse);
    await rig.loaded(tester);
    expect(rig.state.ready, isTrue);
    expect(rig.state.setup.eraIds, ['medieval'], reason: 'unknown id dropped');
    expect(rig.state.setup.regionId, 'europe');
    expect(rig.state.setup.time, PlayTime.oneMinute);
    expect(rig.api.countedFilters, hasLength(1));
    expect(rig.api.countedFilters.single.eraIds, ['medieval']);
    expect(rig.api.countedFilters.single.kind, 'real');
    expect(rig.state.count, isA<PoolCountReady>());
  });

  testWidgets('no saved value: the defaults', (tester) async {
    final rig = _Rig();
    addTearDown(rig.close);
    await rig.loaded(tester);
    expect(rig.state.setup, PlaySetup.defaults);
  });

  testWidgets('a failing lists request gives loadError and reload retries', (
    tester,
  ) async {
    final rig = _Rig();
    addTearDown(rig.close);
    rig.api.optionsError = const NetworkError();
    await rig.loaded(tester);
    expect(rig.state.loadError, isA<NetworkError>());
    expect(rig.state.ready, isFalse);
    rig.api.optionsError = null;
    rig.ctrl.reload();
    await rig.loaded(tester);
    expect(rig.state.ready, isTrue);
    expect(rig.state.loadError, isNull);
  });

  testWidgets('quick changes are counted once, 300 ms after the last', (
    tester,
  ) async {
    final rig = _Rig();
    addTearDown(rig.close);
    await rig.loaded(tester);
    expect(rig.api.countedFilters, hasLength(1));

    rig.ctrl.toggleEra('ancient');
    await tester.pump(const Duration(milliseconds: 200));
    rig.ctrl.toggleEra('medieval');
    await tester.pump(const Duration(milliseconds: 200));
    rig.ctrl.selectRegion('asia');
    expect(rig.state.count, isA<PoolCountLoading>());
    await tester.pump(const Duration(milliseconds: 299));
    expect(rig.api.countedFilters, hasLength(1), reason: 'still waiting');
    await tester.pump(const Duration(milliseconds: 5));
    await tester.pump();
    expect(rig.api.countedFilters, hasLength(2));
    expect(rig.api.countedFilters.last.eraIds, ['ancient', 'medieval']);
    expect(rig.api.countedFilters.last.regionId, 'asia');
    expect(rig.state.count, isA<PoolCountReady>());
  });

  testWidgets('the time limit does not change the pool: no new count', (
    tester,
  ) async {
    final rig = _Rig();
    addTearDown(rig.close);
    await rig.loaded(tester);
    rig.ctrl.selectTime(PlayTime.thirtySeconds);
    await tester.pump(const Duration(milliseconds: 400));
    expect(rig.api.countedFilters, hasLength(1));
    expect(rig.state.count, isA<PoolCountReady>());
    expect(rig.storage.saves.last.time, PlayTime.thirtySeconds);
  });

  testWidgets('a slow old answer never overwrites the newer one', (
    tester,
  ) async {
    final rig = _Rig();
    addTearDown(rig.close);
    final slow = Completer<void>();
    // Call 0 = the first count; call 1 = "old" (held back); call 2 = "new".
    rig.api.countGates.addAll([null, slow, null]);
    rig.api.countFor = (f) => f.kind == 'real'
        ? const FreeGameCount(count: 7, enough: true)
        : const FreeGameCount(count: 1, enough: false);
    await rig.loaded(tester);

    rig.ctrl.selectKind(PlayKind.ai); // old request (slow, would say 1)
    await tester.pump(const Duration(milliseconds: 310));
    rig.ctrl.selectKind(PlayKind.real); // new request
    await tester.pump(const Duration(milliseconds: 310));
    await tester.pump();
    expect((rig.state.count as PoolCountReady).count, 7);

    slow.complete(); // the old answer arrives late
    await tester.pump();
    await tester.pump();
    expect((rig.state.count as PoolCountReady).count, 7);
  });

  testWidgets('fewer than 5 images: the game cannot be started', (
    tester,
  ) async {
    final rig = _Rig();
    addTearDown(rig.close);
    rig.api.counts.add(const FreeGameCount(count: 3, enough: false));
    await rig.loaded(tester);
    expect(rig.state.canStart, isFalse);
    expect(await rig.ctrl.start(), isNull);
    expect(rig.api.calls, isNot(contains('createFreeGame')));
  });

  testWidgets('a failed count is shown and blocks starting', (tester) async {
    final rig = _Rig();
    addTearDown(rig.close);
    rig.api.counts.add(const NetworkError());
    await rig.loaded(tester);
    expect(rig.state.count, isA<PoolCountFailed>());
    expect(rig.state.canStart, isFalse);
  });

  testWidgets('start sends the chosen filters and time; a double call is one', (
    tester,
  ) async {
    final rig = _Rig();
    addTearDown(rig.close);
    await rig.loaded(tester);
    rig.ctrl.toggleEra('modern');
    rig.ctrl.selectRegion('turkey');
    rig.ctrl.selectKind(PlayKind.ai);
    rig.ctrl.selectTime(PlayTime.twoMinutes);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    final gate = Completer<void>();
    rig.api.createGate = gate;
    rig.api.createdGames.add(createdFree('g9'));
    final first = rig.ctrl.start();
    final second = rig.ctrl.start();
    gate.complete();
    expect(await first, 'g9');
    expect(await second, isNull);
    expect(rig.api.createdFilters, hasLength(1));
    expect(rig.api.createdFilters.single.eraIds, ['modern']);
    expect(rig.api.createdFilters.single.regionId, 'turkey');
    expect(rig.api.createdFilters.single.kind, 'ai');
    expect(rig.api.createdTimeLimits.single, 120);
  });

  testWidgets('a start error is kept and the player can try again', (
    tester,
  ) async {
    final rig = _Rig();
    addTearDown(rig.close);
    await rig.loaded(tester);
    rig.api.createdGames.add(const NotEnoughImages());
    expect(await rig.ctrl.start(), isNull);
    expect(rig.state.actionError, isA<NotEnoughImages>());
    expect(rig.state.busy, PlayBusy.none);
    expect(rig.state.canStart, isTrue);
    rig.ctrl.selectKind(PlayKind.ai);
    expect(rig.state.actionError, isNull, reason: 'cleared by a new choice');
    await tester.pump(const Duration(milliseconds: 400)); // debounce done
  });

  testWidgets('daily: returns the game id, errors are kept', (tester) async {
    final rig = _Rig();
    addTearDown(rig.close);
    await rig.loaded(tester);
    rig.api.dailyGames.add(dailyGame('d1'));
    expect(await rig.ctrl.startDaily(), 'd1');
    final rig2 = _Rig();
    addTearDown(rig2.close);
    await rig2.loaded(tester);
    rig2.api.dailyGames.add(const NotEnoughImages());
    expect(await rig2.ctrl.startDaily(), isNull);
    expect(rig2.state.actionError, isA<NotEnoughImages>());
    expect(rig2.state.busy, PlayBusy.none);
  });
}
