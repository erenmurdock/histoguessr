import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/models/game_models.dart';
import 'package:histoguessr/core/map/geo_point.dart';
import 'package:histoguessr/core/map/guess_map.dart';
import 'package:histoguessr/core/map/map_regions.dart';
import 'package:histoguessr/core/map/opening_camera.dart';
import 'package:histoguessr/core/theme/app_motion.dart';
import 'package:histoguessr/core/widgets/flap_number.dart';
import 'package:histoguessr/core/widgets/phone_photo.dart';
import 'package:histoguessr/features/guess/guess_controller.dart';
import 'package:histoguessr/features/guess/guess_screen.dart';
import 'package:histoguessr/features/guess/guess_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../helpers/fake_game_api.dart';
import '../../helpers/golden_helpers.dart' show loadGoldenFonts;
import 'guess_test_app.dart';

const phones = [Size(360, 740), Size(390, 664), Size(390, 844)];
const desktops = [Size(1536, 730), Size(1920, 910)];

String _n(Size s) => '${s.width.round()}x${s.height.round()}';

/// A12.4d: fixes found while playing on a phone.
void main() {
  setUpAll(loadGoldenFonts);

  late GuessTestEnv env;
  setUp(() => env = GuessTestEnv());

  Finder key(String k) => find.byKey(ValueKey(k));

  Future<void> settle(WidgetTester tester, [int frames = 6]) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  Future<void> run(WidgetTester tester, Duration total) async {
    const step = Duration(milliseconds: 25);
    for (var t = Duration.zero; t < total; t += step) {
      await tester.pump(step);
    }
  }

  Future<void> open(WidgetTester tester, Size size, {int total = 0}) async {
    env.api.startRounds.add(
      makeStart(makeRound(number: 2), game: makeGame(total: total, played: 1)),
    );
    await env.pump(tester, size: size);
  }

  Future<void> submit(
    WidgetTester tester, {
    required Size size,
    required int score,
    int before = 0,
    String? locationTr = 'Cezayir',
    String? titleTr = 'Bir kahvehane önünde',
  }) async {
    if (size.width < 900) {
      await tester.tap(find.text('Nerede?'));
      await settle(tester);
    }
    await tester.tap(key('fake-map'));
    await settle(tester);
    env.api.guessResults.add(
      makeResult(
        number: 2,
        yearScore: score,
        locationScore: 0,
        yearMin: 1899,
        yearMax: 1899,
        titleTr: titleTr,
        locationTr: locationTr,
        locationEn: locationTr == null ? null : 'Algiers',
        game: makeGame(total: before + score, played: 2),
      ),
    );
    await tester.tap(find.text('Tahmin et'));
    await settle(tester);
  }

  /// Leaves of the board with [k] and how many of them are blank.
  (int, int) leaves(WidgetTester tester, String k) {
    final f = tester.widget<FlapNumber>(key(k));
    final slots = flapSlots(f.text, f.minSlots, reserve: f.reserve);
    final digits = slots.where((c) => !isFlapSeparator(c) && c != ' ');
    return (digits.length, digits.where((c) => c.isEmpty).length);
  }

  group('1. phone map opening', () {
    for (final size in phones) {
      testWidgets('no region: the world, every round alike, ${_n(size)}', (
        tester,
      ) async {
        await open(tester, size);
        await tester.tap(find.text('Nerede?'));
        await settle(tester);
        GuessCameraSnapshot opening() =>
            env.probe.lastConfig!.worldCamera!(env.probe.sizes.last);
        expect(env.probe.lastConfig!.initialBounds, isNull);
        final first = opening();
        final world = worldOpeningCamera(env.probe.sizes.last);
        expect(first.center, world.center);
        expect(first.zoom, world.zoom);

        // Full screen and back: the same map instance keeps its camera, no
        // reset and no stored camera is involved.
        await tester.tap(key('phone-map-open'));
        await settle(tester);
        await tester.tap(key('phone-map-shrink'));
        await settle(tester);
        expect(env.probe.instances, 1);
        expect(env.probe.cameraResets, 0);

        // The old round's map leaves its result camera behind; the new
        // round's map must not open there.
        env.probe.cameraOnDispose = const GuessCameraSnapshot(
          GeoPoint(-20, 130),
          4,
        );
        await submit(tester, size: size, score: 500);
        await run(tester, const Duration(seconds: 4));
        env.api.startRounds.add(
          makeStart(
            makeRound(number: 3, id: 'round-3'),
            game: makeGame(total: 500, played: 2),
          ),
        );
        await tester.tap(find.text('Sonraki tur'));
        await run(tester, const Duration(seconds: 2));
        expect(env.probe.instances, 2);
        expect(env.probe.controller!.savedCamera, isNull);
        await tester.tap(find.text('Nerede?'));
        await settle(tester);
        final next = opening();
        expect(next.center, first.center);
        expect(next.zoom, first.zoom);
      });
    }

    testWidgets('a region game is unchanged, the desktop opens alike (R1)', (
      tester,
    ) async {
      env.api.meta = const GameMeta(
        isDaily: false,
        dailyDate: null,
        regionId: 'turkey',
      );
      await open(tester, phones.last);
      expect(env.probe.lastConfig!.initialBounds, regionBounds['turkey']);

      env = GuessTestEnv();
      await tester.pumpWidget(const SizedBox());
      await open(tester, desktops.first);
      expect(env.probe.lastConfig!.worldCamera, worldOpeningCamera);
      expect(env.probe.lastConfig!.initialBounds, isNull);
    });
  });

  group('2. place in the answer', () {
    for (final size in [...phones, ...desktops]) {
      testWidgets('one line, the card does not grow, ${_n(size)}', (
        tester,
      ) async {
        await open(tester, size);
        expect(find.textContaining('Cezayir'), findsNothing);
        expect(find.textContaining('Doğru cevap'), findsNothing);
        await submit(tester, size: size, score: 700);
        await run(tester, const Duration(seconds: 4));
        final text = tester.widget<Text>(key('answer-eyebrow'));
        expect(text.data, 'Doğru cevap · Cezayir');
        final line = tester.getSize(key('answer-eyebrow')).height;
        final card = tester.getSize(key('answer-card')).height;

        env = GuessTestEnv();
        await tester.pumpWidget(const SizedBox());
        await open(tester, size);
        await submit(
          tester,
          size: size,
          score: 700,
          locationTr: 'Çok uzun bir yer adı, ' * 8,
        );
        await run(tester, const Duration(seconds: 4));
        expect(tester.getSize(key('answer-eyebrow')).height, line);
        expect(tester.getSize(key('answer-card')).height, card);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('no label from the server: only "Doğru cevap"', (tester) async {
      await open(tester, phones.last);
      await submit(tester, size: phones.last, score: 7, locationTr: null);
      await run(tester, const Duration(seconds: 4));
      expect(find.text('Doğru cevap'), findsOneWidget);
    });

    testWidgets('English', (tester) async {
      env = GuessTestEnv(locale: const Locale('en'));
      final handle = tester.ensureSemantics();
      await open(tester, desktops.first);
      await tester.tap(key('fake-map'));
      await settle(tester);
      env.api.guessResults.add(makeResult(locationEn: 'Algiers'));
      await tester.tap(find.text('Guess'));
      await run(tester, const Duration(seconds: 4));
      expect(find.text('Correct answer · Algiers'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('Correct answer · Algiers')),
        findsWidgets,
      );
      handle.dispose();
    });
  });

  group('3. no empty leaves', () {
    const cases = [(0, 1), (7, 1), (544, 3), (2522, 4)];
    for (final size in [...phones, ...desktops]) {
      testWidgets('round score and total, ${_n(size)}', (tester) async {
        final total = size.width < 900 ? 'phone-score-flaps' : 'score-flaps';
        for (final (score, digits) in cases) {
          env = GuessTestEnv();
          await tester.pumpWidget(const SizedBox());
          await open(tester, size);
          expect(leaves(tester, total), (1, 0), reason: 'total before');
          await submit(tester, size: size, score: score);

          // From the first frame of the sequence the boards have the room
          // of the final value and nothing moves until the end.
          expect(leaves(tester, 'round-score-flaps').$1, digits);
          expect(leaves(tester, total).$1, digits);
          final round0 = tester.getSize(key('round-score-flaps'));
          final total0 = tester.getRect(key(total));
          for (var i = 0; i < 40; i++) {
            await tester.pump(const Duration(milliseconds: 100));
            expect(tester.getSize(key('round-score-flaps')), round0);
            expect(tester.getRect(key(total)), total0);
          }
          expect(leaves(tester, 'round-score-flaps'), (digits, 0));
          expect(leaves(tester, total), (digits, 0));
          expect(tester.takeException(), isNull);
        }
      });
    }

    for (final size in phones) {
      testWidgets('the bars take the freed room, ${_n(size)}', (tester) async {
        final widths = <int, double>{};
        for (final score in [7, 2522]) {
          env = GuessTestEnv();
          await tester.pumpWidget(const SizedBox());
          await open(tester, size);
          await submit(tester, size: size, score: score);
          await run(tester, const Duration(seconds: 4));
          final card = tester.getRect(key('phone-score-card'));
          final board = tester.getRect(key('round-score-flaps'));
          expect(board.left, closeTo(card.left + 12, 0.5));
          final bar = tester.getRect(find.text('Zaman'));
          expect(bar.left, closeTo(board.right + 14, 0.5));
          widths[score] = card.right - bar.left;
          // The total stays at the right edge.
          expect(
            tester.getRect(key('phone-score-flaps')).right,
            greaterThan(size.width - 20),
          );
        }
        expect(widths[7]!, greaterThan(widths[2522]! + 60));
      });
    }
  });

  group('4. gain badge', () {
    for (final size in [...phones, const Size(844, 390)]) {
      testWidgets('whole, over the photo, off the buttons, ${_n(size)}', (
        tester,
      ) async {
        await open(tester, size);
        await submit(tester, size: size, score: 544);
        for (var i = 0; i < 80 && !tester.any(key('score-gain-badge')); i++) {
          await tester.pump(const Duration(milliseconds: 25));
        }
        await tester.pump(AppMotion.gainBadge * 0.4);
        expect(find.text('+544'), findsOneWidget);
        final badge = tester.getRect(key('score-gain-badge'));
        final photo = tester.getRect(find.byType(PhonePhoto));
        expect(photo.contains(badge.topLeft), isTrue);
        expect(photo.contains(badge.bottomRight), isTrue);
        expect(
          badge.overlaps(tester.getRect(key('photo-fullscreen'))),
          isFalse,
        );
        expect(
          badge.overlaps(tester.getRect(find.text('Gerçek arşiv fotoğrafı'))),
          isFalse,
        );
        // Painted after the photo: it is the topmost thing there.
        final paints = tester.binding.rootElement!;
        final order = <Element>[];
        void walk(Element e) {
          order.add(e);
          e.visitChildren(walk);
        }

        walk(paints);
        expect(
          order.indexOf(tester.element(key('score-gain-badge'))),
          greaterThan(order.indexOf(tester.element(key('photo-fullscreen')))),
        );
      });
    }
  });

  group('5. "Tamam" on the full-screen map', () {
    for (final size in phones) {
      testWidgets('only with a pin; shrinks, never submits, ${_n(size)}', (
        tester,
      ) async {
        tester.view.padding = const FakeViewPadding(bottom: 34);
        addTearDown(tester.view.resetPadding);
        await open(tester, size);
        await tester.tap(find.text('Nerede?'));
        await settle(tester);
        expect(key('phone-map-done'), findsNothing);
        await tester.tap(key('phone-map-open'));
        await settle(tester);
        expect(key('phone-map-done'), findsNothing);

        await tester.tap(key('fake-map'));
        await settle(tester);
        final done = tester.getRect(key('phone-map-done'));
        expect(find.text('Tamam'), findsOneWidget);
        expect(done.height, greaterThanOrEqualTo(48));
        expect(done.left, 8);
        expect(done.right, size.width - 8);
        expect(done.bottom, lessThanOrEqualTo(size.height - 34));
        expect(
          tester.getRect(key('phone-place')).bottom,
          lessThanOrEqualTo(done.top),
        );
        expect(
          tester.getRect(key('phone-map-shrink')).bottom,
          lessThanOrEqualTo(done.top),
        );

        await tester.tap(key('phone-map-done'));
        await settle(tester);
        expect(key('phone-map-full'), findsNothing);
        expect(key('phone-map-done'), findsNothing);
        expect(key('phone-map-card').hitTestable(), findsOneWidget);
        final state = ProviderScope.containerOf(
          tester.element(find.byType(GuessScreen)),
        ).read(guessControllerProvider('g1'));
        expect(state.pin, env.probe.tapPoint);
        expect(state.phase, GuessPhase.playing);
        expect(env.api.calls, isNot(contains('submitGuess')));
        expect(env.probe.instances, 1);
      });
    }

    testWidgets('English; not on the result map', (tester) async {
      env = GuessTestEnv(locale: const Locale('en'));
      await open(tester, phones.last);
      await tester.tap(find.text('Where?'));
      await settle(tester);
      await tester.tap(key('phone-map-open'));
      await settle(tester);
      await tester.tap(key('fake-map'));
      await settle(tester);
      expect(find.text('Done'), findsOneWidget);
      await tester.tap(find.text('Done'));
      await settle(tester);
      env.api.guessResults.add(makeResult());
      await tester.tap(find.text('Guess'));
      await run(tester, const Duration(seconds: 4));
      expect(find.text('Done'), findsNothing);
    });
  });
}
