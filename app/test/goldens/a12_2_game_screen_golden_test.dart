@Tags(['golden'])
library;

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_motion.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/guess_models.dart';
import 'package:histoguessr/core/api/models/round_models.dart';
import 'package:histoguessr/core/widgets/input_modality.dart';
import 'package:histoguessr/core/widgets/tour_help_button.dart';
import 'package:histoguessr/features/guess/guess_screen.dart';

import '../features/guess/guess_test_app.dart';
import '../helpers/fake_game_api.dart';
import '../helpers/golden_helpers.dart';

/// A12.2 game screen at the sizes and states the older goldens do not show:
/// short and wide windows, 5:4 and portrait photos, open hints, the result
/// with its timeline at 1536×730, a long place name, "time ran out", the
/// phone result (small and landscape) and step 2 of the first-game tour.
/// The photos are drawn here (a sepia gradient with a horizon line) so the
/// fit and the film frame are visible.
/// Regenerate ONLY this file: `flutter test --update-goldens
/// test/goldens/a12_2_game_screen_golden_test.dart`.
Future<Uint8List> _drawPhoto(int width, int height) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final w = width.toDouble();
  final h = height.toDouble();
  canvas.drawRect(
    Rect.fromLTWH(0, 0, w, h),
    Paint()
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(0, h),
        const [Color(0xFFD9C7A3), Color(0xFF8C7352), Color(0xFF4A3B29)],
        const [0, 0.55, 1],
      ),
  );
  canvas.drawRect(
    Rect.fromLTWH(0, h * 0.55, w, h * 0.02),
    Paint()..color = const Color(0xFF2F2619),
  );
  canvas.drawCircle(
    Offset(w * 0.7, h * 0.3),
    h * 0.08,
    Paint()..color = const Color(0xFFF1E6CC),
  );
  final image = await recorder.endRecording().toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

void main() {
  setUpAll(loadGoldenFonts);

  Future<GuessTestEnv> open(
    WidgetTester tester,
    Size size, {
    List<HintCard> hints = const [],
    bool timed = true,
    int imageWidth = 1600,
    int imageHeight = 1067,
  }) async {
    late Uint8List photo;
    await tester.runAsync(() async {
      photo = await _drawPhoto(imageWidth ~/ 8, imageHeight ~/ 8);
    });
    final env = GuessTestEnv(photoBytes: photo);
    env.api.startRounds.add(
      makeStart(
        makeRound(
          number: 2,
          deadline: timed ? t0.add(const Duration(seconds: 84)) : null,
          hints: hints,
          imageWidth: imageWidth,
          imageHeight: imageHeight,
        ),
        game: makeGame(total: 6404, played: 1),
      ),
    );
    InputModality.reset();
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(env.app());
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    await tester.runAsync(() async {
      await precacheImage(
        MemoryImage(photo),
        tester.element(find.byType(GuessScreen)),
      );
    });
    await tester.pump();
    // A12.3: let the photo finish developing.
    await tester.pump(AppMotion.develop);
    await tester.pump(const Duration(milliseconds: 400));
    return env;
  }

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('$name.png'));
  }

  Future<void> pin(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('fake-map')));
    await tester.pump(const Duration(milliseconds: 10));
  }

  Future<void> result(
    WidgetTester tester,
    GuessTestEnv env,
    GuessResult r,
  ) async {
    await pin(tester);
    env.api.guessResults.add(r);
    final dock = find.byKey(const ValueKey('dock-submit')).hitTestable();
    await tester.tap(
      dock.evaluate().isEmpty
          ? find.byKey(const ValueKey('mobile-submit'))
          : dock,
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    // A12.3: the result sequence and the score badge, frame by frame (one
    // long pump would be a single frame).
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  GuessResult answer({String? title}) => makeResult(
    number: 2,
    game: makeGame(total: 13994, played: 2),
    yearScore: 3573,
    locationScore: 4517,
    hintPenalty: 500,
    guessYear: 1900,
    yearMin: 1907,
    yearMax: 1907,
    author: 'Abdullah Biraderler',
    license: 'Public Domain',
    titleTr: title ?? 'Boğaz kıyısı, İstanbul',
    allHints: [hintCard(1), hintCard(2), hintCard(3)],
    story: const RoundStory(
      tr:
          'Fotoğraf, Boğaz kıyısındaki yalıların önünden geçen bir vapuru '
          'gösteriyor. 1900\'lerin başında vapur seferleri şehrin iki '
          'yakasını birbirine bağlayan en önemli yoldu; iskeleler her sabah '
          'kalabalıklaşırdı.',
      en: null,
      sourceUrl: 'https://example.org/bogaz',
    ),
  );

  // ---- guessing --------------------------------------------------------

  for (final (size, name) in const [
    (Size(1536, 730), 'a12_2_guess_1536x730'),
    (Size(1920, 910), 'a12_2_guess_1920x910'),
    (Size(900, 500), 'a12_2_guess_900x500'),
  ]) {
    testWidgets(name, (tester) async {
      await open(tester, size, hints: [hintCard(1)]);
      await pin(tester);
      await shot(tester, name);
    });
  }

  testWidgets('a12_2_guess_photo_5x4', (tester) async {
    await open(
      tester,
      const Size(1536, 730),
      imageWidth: 1336,
      imageHeight: 1072,
    );
    await shot(tester, 'a12_2_guess_photo_5x4');
  });

  testWidgets('a12_2_guess_photo_portrait', (tester) async {
    await open(
      tester,
      const Size(1440, 900),
      timed: false,
      imageWidth: 712,
      imageHeight: 1072,
    );
    await shot(tester, 'a12_2_guess_photo_portrait');
  });

  testWidgets('a12_2_guess_hints_open', (tester) async {
    await open(
      tester,
      const Size(1440, 900),
      hints: [hintCard(1), hintCard(2), hintCard(3)],
    );
    await shot(tester, 'a12_2_guess_hints_open');
  });

  // ---- round result ----------------------------------------------------

  for (final (size, name) in const [
    (Size(1536, 730), 'a12_2_result_1536x730'),
    (Size(900, 500), 'a12_2_result_900x500'),
  ]) {
    testWidgets(name, (tester) async {
      final env = await open(tester, size, hints: [hintCard(1)]);
      await result(tester, env, answer());
      await shot(tester, name);
    });
  }

  testWidgets('a12_2_result_long_place', (tester) async {
    final env = await open(tester, const Size(1440, 900));
    await result(
      tester,
      env,
      answer(
        title: 'Galata Köprüsü ve Eminönü Meydanı, Haliç kıyısı, İstanbul',
      ),
    );
    await shot(tester, 'a12_2_result_long_place');
  });

  testWidgets('a12_2_result_timed_out', (tester) async {
    final env = await open(tester, const Size(1440, 900));
    await pin(tester);
    env.api.guessResults.add(const RoundAlreadyGuessed());
    env.api.startRounds.add(
      makeStart(
        makeRound(id: 'round-3', number: 3),
        game: makeGame(total: 6404, played: 2),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('dock-submit')));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    await shot(tester, 'a12_2_result_timed_out');
  });

  // ---- phone result ------------------------------------------------------

  for (final (size, name) in const [
    (Size(360, 640), 'a12_2_phone_result_360x640'),
    (Size(844, 390), 'a12_2_phone_result_landscape'),
  ]) {
    testWidgets(name, (tester) async {
      final env = await open(tester, size, hints: [hintCard(1)]);
      await tester.tap(find.byKey(const ValueKey('phone-tab-1')));
      await tester.pump();
      await result(tester, env, answer());
      await shot(tester, name);
    });
  }

  // ---- first-game tour, step 2 (the map) ----------------------------------

  Future<void> tourStep2(WidgetTester tester) async {
    await tester.tap(find.byType(TourHelpButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('tour-next')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('a12_2_tour_step2_desktop', (tester) async {
    await open(tester, const Size(1440, 900));
    await tourStep2(tester);
    await shot(tester, 'a12_2_tour_step2_desktop');
  });

  testWidgets('a12_2_tour_step2_phone', (tester) async {
    await open(tester, const Size(390, 844));
    await tourStep2(tester);
    await shot(tester, 'a12_2_tour_step2_phone');
  });
}
