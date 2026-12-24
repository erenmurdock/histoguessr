@Tags(['golden'])
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/guess_models.dart';
import 'package:histoguessr/core/api/models/round_models.dart';
import 'package:histoguessr/core/widgets/input_modality.dart';
import 'package:histoguessr/core/widgets/tour_help_button.dart';
import 'package:histoguessr/features/guess/guess_screen.dart';

import '../features/guess/guess_test_app.dart';
import '../helpers/fake_game_api.dart';
import '../helpers/golden_helpers.dart';

/// A12.2 REVIEW images (temporary). They are written to the git-ignored
/// `content/_local/a12_2_inceleme/`, never next to the repo goldens. Run
/// ONLY: `flutter test --update-goldens test/goldens/a12_2_review_golden_test.dart`.
const _dir = '../../../content/_local/a12_2_inceleme';

Uint8List _photo(String name) =>
    File('../content/_local/a12_2_inceleme/$name').readAsBytesSync();

void main() {
  setUpAll(loadGoldenFonts);

  Future<GuessTestEnv> open(
    WidgetTester tester,
    Size size, {
    List<HintCard> hints = const [],
    bool timed = true,
    String photo = '_photo.png',
    int imageWidth = 1600,
    int imageHeight = 1067,
  }) async {
    final env = GuessTestEnv(photoBytes: _photo(photo));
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
        MemoryImage(env.photoBytes!),
        tester.element(find.byType(GuessScreen)),
      );
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    return env;
  }

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_dir/$name.png'),
    );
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
    await tester.tap(
      find.byKey(const ValueKey('dock-submit')).hitTestable().evaluate().isEmpty
          ? find.byKey(const ValueKey('mobile-submit'))
          : find.byKey(const ValueKey('dock-submit')),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    await tester.pump(const Duration(seconds: 2));
  }

  GuessResult answer({String? title, bool story = false, int penalty = 500}) =>
      makeResult(
        number: 2,
        game: makeGame(total: 13994, played: 2),
        yearScore: 3573,
        locationScore: 4517,
        hintPenalty: penalty,
        guessYear: 1900,
        yearMin: 1907,
        yearMax: 1907,
        author: 'Abdullah Biraderler',
        license: 'Public Domain',
        titleTr: title ?? 'Boğaz kıyısı, İstanbul',
        allHints: [hintCard(1), hintCard(2), hintCard(3)],
        story: story
            ? const RoundStory(
                tr:
                    'Fotoğraf, Boğaz kıyısındaki yalıların önünden geçen bir '
                    'vapuru gösteriyor. 1900\'lerin başında vapur seferleri '
                    'şehrin iki yakasını birbirine bağlayan en önemli yoldu; '
                    'iskeleler her sabah kalabalıklaşırdı.',
                en: null,
                sourceUrl: 'https://example.org/bogaz',
              )
            : null,
      );

  // ---- guessing --------------------------------------------------------

  for (final (size, name) in const [
    (Size(1440, 900), 'b01_tahmin_1440x900'),
    (Size(1536, 730), 'b02_tahmin_1536x730_3x2'),
    (Size(1920, 910), 'b04_tahmin_1920x910'),
    (Size(1024, 768), 'b05_tahmin_1024x768'),
    (Size(900, 500), 'b06_tahmin_900x500'),
  ]) {
    testWidgets(name, (tester) async {
      await open(tester, size, hints: [hintCard(1)]);
      await pin(tester);
      await shot(tester, name);
    });
  }

  testWidgets('b03 1536x730 5:4', (tester) async {
    await open(
      tester,
      const Size(1536, 730),
      photo: '_photo_54.png',
      imageWidth: 1333,
      imageHeight: 1067,
    );
    await shot(tester, 'b03_tahmin_1536x730_5x4');
  });

  testWidgets('b07 portrait photo', (tester) async {
    await open(
      tester,
      const Size(1440, 900),
      timed: false,
      photo: '_photo_portrait.png',
      imageWidth: 711,
      imageHeight: 1067,
    );
    await shot(tester, 'b07_tahmin_dikey_foto');
  });

  testWidgets('b08 hints open', (tester) async {
    await open(
      tester,
      const Size(1440, 900),
      hints: [hintCard(1), hintCard(2), hintCard(3)],
    );
    await shot(tester, 'b08_tahmin_ipuclari_acik');
  });

  testWidgets('b09 map enlarged', (tester) async {
    await open(tester, const Size(1440, 900), hints: [hintCard(1)]);
    await pin(tester);
    await tester.tap(find.byKey(const ValueKey('map-enlarge')));
    await shot(tester, 'b09_tahmin_harita_buyuk');
  });

  // ---- round result ----------------------------------------------------

  for (final (size, name) in const [
    (Size(1440, 900), 'b10_sonuc_1440x900'),
    (Size(1536, 730), 'b11_sonuc_1536x730'),
    (Size(900, 500), 'b12_sonuc_900x500'),
  ]) {
    testWidgets(name, (tester) async {
      final env = await open(tester, size, hints: [hintCard(1)]);
      await result(tester, env, answer(story: true));
      await shot(tester, name);
    });
  }

  testWidgets('b13 long place name', (tester) async {
    final env = await open(tester, const Size(1440, 900));
    await result(
      tester,
      env,
      answer(
        title: 'Galata Köprüsü ve Eminönü Meydanı, Haliç kıyısı, İstanbul',
        story: true,
      ),
    );
    await shot(tester, 'b13_sonuc_uzun_yer_adi');
  });

  testWidgets('b14 time ran out', (tester) async {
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
    await shot(tester, 'b14_sonuc_sure_doldu');
  });

  // ---- phone result ------------------------------------------------------

  for (final (size, name) in const [
    (Size(390, 844), 'b15_telefon_sonuc_390x844'),
    (Size(360, 640), 'b16_telefon_sonuc_360x640'),
    (Size(844, 390), 'b17_telefon_sonuc_yatay_844x390'),
  ]) {
    testWidgets(name, (tester) async {
      final env = await open(tester, size, hints: [hintCard(1)]);
      if (size.width < 900) {
        await tester.tap(find.byKey(const ValueKey('phone-tab-1')));
        await tester.pump();
      }
      await result(tester, env, answer(story: true));
      await shot(tester, name);
    });
  }

  // ---- first-game tour, step 2 ------------------------------------------

  Future<void> tour(WidgetTester tester, int steps) async {
    await tester.tap(find.byType(TourHelpButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    for (var i = 0; i < steps; i++) {
      await tester.tap(find.byKey(const ValueKey('tour-next')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  testWidgets('b18 tour step 2 desktop', (tester) async {
    await open(tester, const Size(1440, 900));
    await tour(tester, 1);
    await shot(tester, 'b18_tur_adim2_masaustu');
  });

  testWidgets('b19 tour step 2 phone', (tester) async {
    await open(tester, const Size(390, 844));
    await tour(tester, 1);
    await shot(tester, 'b19_tur_adim2_telefon');
  });
}
