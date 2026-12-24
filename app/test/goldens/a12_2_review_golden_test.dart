@Tags(['golden'])
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
    bool portrait = false,
  }) async {
    final env = GuessTestEnv(photoBytes: _photo(photo));
    env.api.startRounds.add(
      makeStart(
        makeRound(
          number: 2,
          deadline: timed ? t0.add(const Duration(seconds: 84)) : null,
          hints: hints,
          imageWidth: portrait ? 711 : 1600,
          imageHeight: 1067,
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

  testWidgets('desktop 1440x900 empty', (tester) async {
    await open(tester, const Size(1440, 900));
    await shot(tester, 'a01_masaustu_1440x900_bos');
  });

  testWidgets('desktop 1440x900 pin', (tester) async {
    await open(tester, const Size(1440, 900));
    await pin(tester);
    await shot(tester, 'a02_masaustu_1440x900_igneli');
  });

  testWidgets('desktop 1440x900 two hints', (tester) async {
    await open(
      tester,
      const Size(1440, 900),
      hints: [hintCard(1), hintCard(2)],
    );
    await shot(tester, 'a03_masaustu_1440x900_iki_ipucu');
  });

  testWidgets('desktop 1440x900 map 520', (tester) async {
    final env = await open(tester, const Size(1440, 900));
    env.probe.userPointerMove();
    await shot(tester, 'a04_masaustu_1440x900_harita520');
  });

  testWidgets('desktop 1440x900 map 65', (tester) async {
    await open(tester, const Size(1440, 900), hints: [hintCard(1)]);
    await tester.tap(find.byKey(const ValueKey('corner-map-enlarge')));
    await shot(tester, 'a05_masaustu_1440x900_harita65');
  });

  testWidgets('desktop 1366x650', (tester) async {
    await open(tester, const Size(1366, 650), hints: [hintCard(1)]);
    await pin(tester);
    await shot(tester, 'a06_masaustu_1366x650');
  });

  testWidgets('desktop 900x500', (tester) async {
    await open(tester, const Size(900, 500), hints: [hintCard(1), hintCard(2)]);
    await shot(tester, 'a07_masaustu_900x500');
  });

  testWidgets('desktop BC year, portrait photo (contain)', (tester) async {
    await open(
      tester,
      const Size(1440, 900),
      timed: false,
      photo: '_photo_portrait.png',
      portrait: true,
    );
    final track = find.byKey(const ValueKey('dock-year-slider-track'));
    final rect = tester.getRect(track);
    await tester.tapAt(Offset(rect.left + rect.width * 0.1, rect.center.dy));
    await shot(tester, 'a08_masaustu_mo_yil_dikey_foto');
  });

  testWidgets('phone 390x844 when', (tester) async {
    await open(tester, const Size(390, 844), hints: [hintCard(1)]);
    await shot(tester, 'a09_telefon_390x844_ne_zaman');
  });

  testWidgets('phone 390x844 where', (tester) async {
    await open(tester, const Size(390, 844));
    await tester.tap(find.byKey(const ValueKey('phone-tab-1')));
    await tester.pump();
    await pin(tester);
    await shot(tester, 'a10_telefon_390x844_nerede');
  });

  testWidgets('phone 360x640', (tester) async {
    await open(tester, const Size(360, 640));
    await shot(tester, 'a11_telefon_360x640');
  });

  testWidgets('phone landscape 844x390', (tester) async {
    await open(tester, const Size(844, 390));
    await shot(tester, 'a12_telefon_yatay_844x390');
  });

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

  testWidgets('tour step 1 desktop', (tester) async {
    await open(tester, const Size(1440, 900));
    await tour(tester, 0);
    await shot(tester, 'a13_tur_adim1_masaustu');
  });

  testWidgets('tour step 2 desktop', (tester) async {
    await open(tester, const Size(1440, 900));
    await tour(tester, 1);
    await shot(tester, 'a14_tur_adim2_masaustu');
  });

  testWidgets('tour step 1 phone', (tester) async {
    await open(tester, const Size(390, 844));
    await tour(tester, 0);
    await shot(tester, 'a15_tur_adim1_telefon');
  });

  testWidgets('tour step 2 phone', (tester) async {
    await open(tester, const Size(390, 844));
    await tour(tester, 1);
    await shot(tester, 'a16_tur_adim2_telefon');
  });
}
