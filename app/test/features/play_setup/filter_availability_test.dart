// R1: eras and the AI type with few photos are left out of /oyna and /oda.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/game_models.dart';
import 'package:histoguessr/core/providers.dart';
import 'package:histoguessr/core/widgets/option_grid.dart';
import 'package:histoguessr/core/widgets/skeleton_box.dart';
import 'package:histoguessr/features/play_setup/filter_availability.dart';
import 'package:histoguessr/features/play_setup/play_setup_controller.dart';
import 'package:histoguessr/features/play_setup/play_setup_state.dart';

import '../../helpers/fake_game_api.dart';
import '../../helpers/golden_helpers.dart' show loadGoldenFonts;
import '../../helpers/tap_target_audit.dart';
import '../room/room_layout_test.dart' show scrollable;
import '../room/room_test_env.dart';
import 'play_setup_test_env.dart';

FreeGameCount _count(int n) => FreeGameCount(count: n, enough: n >= 5);

/// Few photos for [eras] and, unless [ai], for the AI type.
FreeGameCount Function(FreeGameFilters) few(
  Set<String> eras, {
  bool ai = false,
}) => (f) {
  final ids = f.eraIds ?? const <String>[];
  if (f.kind == 'ai' && !ai) return _count(12);
  if (ids.length == 1 && eras.contains(ids.single)) return _count(6);
  return _count(128);
};

Finder _tile(String label) => find.widgetWithText(OptionTile, label);

void main() {
  setUpAll(loadGoldenFonts);

  group('counting', () {
    late FakeGameApi api;
    setUp(() => api = FakeGameApi());

    Future<FilterAvailability> read(
      List<String> eras, {
      Duration timeout = const Duration(seconds: 3),
    }) {
      final c = ProviderContainer(
        overrides: [
          gameApiProvider.overrideWithValue(api),
          offerTimeoutProvider.overrideWithValue(timeout),
        ],
      );
      addTearDown(c.dispose);
      final key = availabilityKey(
        FilterOptions(eraIds: eras, regionIds: const []),
      );
      return c.read(filterAvailabilityProvider(key).future);
    }

    test('19 is too few, 20 is enough', () async {
      expect(minPhotosToOffer, 20);
      api.countFor = (f) =>
          _count(f.kind == 'ai' || f.eraIds!.single == 'ancient' ? 19 : 20);
      final a = await read(['ancient', 'modern']);
      expect(a.fewEras, {'ancient'});
      expect(a.fewAi, isTrue);
      // One question for AI and one per era, nothing else.
      expect(
        [for (final f in api.countedFilters) '${f.eraIds} ${f.kind}'],
        ['null ai', '[ancient] null', '[modern] null'],
      );
    });

    test('a failed count offers the option', () async {
      api.countFor = (f) =>
          f.kind == 'ai' ? throw const NetworkError() : _count(3);
      final a = await read(['ancient']);
      expect(a.fewAi, isFalse);
      expect(a.fewEras, {'ancient'});
    });

    test('a late count offers the option', () async {
      // The AI count never comes.
      api.countGates.add(Completer<void>());
      api.countFor = (_) => _count(3);
      final a = await read([
        'ancient',
      ], timeout: const Duration(milliseconds: 30));
      expect(a.fewAi, isFalse);
      expect(a.fewEras, {'ancient'});
    });
  });

  group('the rules', () {
    const a = FilterAvailability(fewEras: {'ancient', 'medieval'}, fewAi: true);

    test('what is offered', () {
      expect(a.eras(['ancient', 'modern']), ['modern']);
      expect(a.kinds(), isEmpty);
      expect(FilterAvailability.all.kinds(), PlayKind.values);
      expect(FilterAvailability.all.hidesAny, isFalse);
    });

    test('an open room keeps what it has chosen', () {
      expect(a.eras(['ancient', 'medieval', 'modern'], keep: ['medieval']), [
        'medieval',
        'modern',
      ]);
      expect(a.kinds(keep: PlayKind.ai), contains(PlayKind.ai));
      expect(a.kinds(keep: PlayKind.real), [PlayKind.all, PlayKind.real]);
    });

    test('a remembered setup loses what is gone', () {
      final s = a.sanitize(
        const PlaySetup(
          eraIds: ['ancient', 'modern'],
          regionId: 'europe',
          kind: PlayKind.ai,
          time: PlayTime.oneMinute,
        ),
      );
      expect(s.eraIds, ['modern']);
      expect(s.kind, PlayKind.all);
      expect(s.regionId, 'europe');
      expect(s.time, PlayTime.oneMinute);
    });

    test('rows of nearly equal length', () {
      expect(
        [for (var n = 1; n <= 7; n++) evenColumns(n, 4)],
        [1, 2, 3, 4, 3, 3, 4],
      );
    });
  });

  group('/oyna', () {
    testWidgets('left out, and a remembered choice goes with them', (
      tester,
    ) async {
      final env = PlayEnv(
        countsOptions: true,
        saved: const PlaySetup(
          eraIds: ['ancient', 'modern'],
          kind: PlayKind.ai,
          time: PlayTime.twoMinutes,
        ),
      );
      env.api.countFor = few({'ancient', 'medieval'});
      await env.open(tester);
      expect(_tile('Antik'), findsNothing);
      expect(_tile('Orta Çağ'), findsNothing);
      expect(_tile('Erken modern'), findsOneWidget);
      expect(find.text('Fotoğraf türü'), findsNothing);
      expect(find.text('AI canlandırma'), findsNothing);
      expect(env.storage.stored!.eraIds, ['modern']);
      expect(env.storage.stored!.kind, PlayKind.all);
      expect(env.storage.stored!.time, PlayTime.twoMinutes);
      // What is counted for the page is the setup the player sees.
      expect(env.api.countedFilters.last.eraIds, ['modern']);
      expect(env.api.countedFilters.last.kind, isNull);
    });

    testWidgets('no era with enough photos: no era question', (tester) async {
      final env = PlayEnv(countsOptions: true);
      env.api.countFor = few({...env.api.options.eraIds}, ai: true);
      await env.open(tester);
      expect(find.text('Birden fazla seçebilirsin'), findsNothing);
      expect(_tile('Tüm dönemler'), findsNothing);
      expect(_tile('Dünya'), findsOneWidget);
      expect(_tile('AI canlandırma'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tiles appear only when it is known what is offered', (
      tester,
    ) async {
      final env = PlayEnv(countsOptions: true);
      env.api.countGates.add(Completer<void>());
      env.api.countFor = few({'ancient'});
      await env.open(tester);
      expect(find.byType(SkeletonBox), findsWidgets);
      expect(_tile('Erken modern'), findsNothing);
      // Three seconds at most; the unanswered one (AI) is then offered.
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 50));
      expect(_tile('Erken modern'), findsOneWidget);
      expect(_tile('Antik'), findsNothing);
      expect(_tile('AI canlandırma'), findsOneWidget);
    });

    testWidgets('the lists of the admin panel stay whole', (tester) async {
      final env = PlayEnv(countsOptions: true);
      env.api.countFor = few({'ancient'});
      await env.open(tester);
      final c = ProviderScope.containerOf(
        tester.element(find.byType(Scaffold).first),
      );
      final options = await c.read(filterOptionsProvider.future);
      expect(options.eraIds, contains('ancient'));
    });
  });

  group('/oda', () {
    testWidgets('left out on the entry page', (tester) async {
      final env = RoomEnv(location: '/oda', countsOptions: true);
      env.api.countFor = few({'ancient', 'medieval'});
      await env.open(tester);
      expect(_tile('Antik'), findsNothing);
      expect(_tile('Erken modern'), findsOneWidget);
      expect(find.text('Fotoğraf türü'), findsNothing);
    });

    testWidgets('an open room shows its own choice in the settings', (
      tester,
    ) async {
      final env = RoomEnv(user: 'owner', countsOptions: true);
      env.api.countFor = few({'ancient', 'medieval'});
      env.server
        ..eraIds = ['ancient']
        ..kind = 'ai';
      await env.open(tester);
      await env.tap(tester, key('room-settings-change'));
      expect(_tile('Antik'), findsOneWidget);
      expect(_tile('Orta Çağ'), findsNothing);
      expect(_tile('AI canlandırma'), findsOneWidget);
      await env.tap(tester, find.text('2 dakika'));
      await env.tap(tester, key('dialog-save'));
      expect(env.server.limit, 120);
      expect(env.server.eraIds, ['ancient']);
      expect(env.server.kind, 'ai');
    });
  });

  // No blank where the questions were, nothing cut off.
  const sizes = [
    Size(360, 740),
    Size(390, 844),
    Size(390, 664),
    Size(768, 1024),
    Size(1440, 900),
    Size(1536, 730),
  ];
  const sets = <String, Set<String>>{
    'two eras less': {'ancient', 'medieval'},
    'three eras less': {'ancient', 'medieval', 'early_modern'},
    'one era left': {
      'ancient',
      'medieval',
      'early_modern',
      'nineteenth_century',
      'early_twentieth',
    },
  };
  for (final size in sizes) {
    final name = '${size.width.toInt()}x${size.height.toInt()}';
    for (final MapEntry(key: what, value: eras) in sets.entries) {
      testWidgets('/oyna $name, $what', (tester) async {
        final handle = tester.ensureSemantics();
        final env = PlayEnv(countsOptions: true);
        env.api.countFor = few(eras);
        await env.open(tester, size: size);
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull);
        expect(smallTapTargets(tester), isEmpty);
        // The tiles of a question fill its row to the same right edge.
        for (final grid in find.byType(OptionGrid).evaluate()) {
          final box = tester.getRect(find.byWidget(grid.widget));
          final tiles = find.descendant(
            of: find.byWidget(grid.widget),
            matching: find.byType(OptionTile),
          );
          final rows = <double, double>{};
          for (final t in tiles.evaluate()) {
            final r = tester.getRect(find.byWidget(t.widget));
            final top = r.top.roundToDouble();
            rows[top] = [
              rows[top] ?? 0.0,
              r.right,
            ].reduce((a, b) => a > b ? a : b);
          }
          for (final right in rows.values) {
            expect(right, closeTo(box.right, 1));
          }
        }
        // No blank between the last thing and the start bar.
        if (size.width < 900) {
          final last = tester.getRect(
            find.byKey(const ValueKey('photos-link')),
          );
          final bar = tester.getRect(find.byKey(const ValueKey('play-bar')));
          if (scrollable(tester) == 0) {
            expect(bar.top - last.bottom, lessThan(48));
          }
        }
        handle.dispose();
      });

      testWidgets('/oda $name, $what', (tester) async {
        final handle = tester.ensureSemantics();
        final env = RoomEnv(location: '/oda', countsOptions: true);
        env.api.countFor = few(eras);
        await env.open(tester, size: size);
        expect(tester.takeException(), isNull);
        expect(smallTapTargets(tester), isEmpty);
        handle.dispose();
      });
    }
  }
}
