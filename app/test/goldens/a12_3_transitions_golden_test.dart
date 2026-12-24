@Tags(['golden'])
library;

import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_motion.dart';
import 'package:histoguessr/core/widgets/input_modality.dart';
import 'package:histoguessr/features/guess/guess_screen.dart';

import '../features/guess/guess_test_app.dart';
import '../helpers/fake_game_api.dart';
import '../helpers/golden_helpers.dart';

/// A12.3 transitions frozen half-way: the film slide to the next round
/// (desktop, phone), a photo developing, and the result sequence when the
/// total has just turned ("+7.000").
/// Regenerate ONLY this file: `flutter test --update-goldens
/// test/goldens/a12_3_transitions_golden_test.dart`.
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

Future<void> _frames(WidgetTester tester, Duration total) async {
  const step = Duration(milliseconds: 16);
  var left = total;
  while (left > Duration.zero) {
    final d = left < step ? left : step;
    await tester.pump(d);
    left -= d;
  }
}

void main() {
  setUpAll(loadGoldenFonts);

  /// Opens round 1 at [size] with a drawn photo; [developed] = wait until
  /// the photo has developed.
  Future<GuessTestEnv> open(
    WidgetTester tester,
    Size size, {
    bool developed = true,
  }) async {
    late Uint8List photo;
    await tester.runAsync(() async {
      photo = await _drawPhoto(200, 133);
    });
    final env = GuessTestEnv(photoBytes: photo);
    env.api.startRounds.add(
      makeStart(makeRound(), game: makeGame(total: 0, played: 0)),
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
    await tester.pump();
    if (developed) await _frames(tester, AppMotion.develop);
    return env;
  }

  Future<void> toResult(
    WidgetTester tester,
    GuessTestEnv env, {
    bool phone = false,
  }) async {
    if (phone) {
      await tester.tap(find.text('Nerede?'));
      await tester.pump(const Duration(milliseconds: 10));
    }
    await tester.tap(find.byKey(const ValueKey('fake-map')));
    await tester.pump(const Duration(milliseconds: 10));
    env.api.guessResults.add(makeResult(guessYear: 1850));
    await tester.tap(buttonLabeled('Tahmin et'));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  testWidgets('a12_3_slide_mid_desktop: next round, frames half-way', (
    tester,
  ) async {
    final env = await open(tester, const Size(1536, 730));
    await toResult(tester, env);
    await _frames(tester, const Duration(milliseconds: 2800));
    env.api.startRoundGate = Completer<void>();
    env.api.startRounds.add(makeStart(makeRound(id: 'round-2', number: 2)));
    await tester.tap(find.byKey(const ValueKey('next-round')));
    await _frames(tester, const Duration(milliseconds: 400));

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('a12_3_slide_mid_desktop.png'),
    );
    env.api.startRoundGate!.complete();
    await _frames(tester, const Duration(seconds: 1));
  });

  testWidgets('a12_3_slide_mid_phone: the photo slides, no holes', (
    tester,
  ) async {
    final env = await open(tester, const Size(390, 844));
    await toResult(tester, env, phone: true);
    await _frames(tester, const Duration(milliseconds: 2800));
    env.api.startRoundGate = Completer<void>();
    env.api.startRounds.add(makeStart(makeRound(id: 'round-2', number: 2)));
    await tester.tap(find.text('Sonraki tur'));
    await _frames(tester, const Duration(milliseconds: 400));

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('a12_3_slide_mid_phone.png'),
    );
    env.api.startRoundGate!.complete();
    await _frames(tester, const Duration(seconds: 1));
  });

  testWidgets('a12_3_develop_mid_desktop: a late photo half developed', (
    tester,
  ) async {
    await open(tester, const Size(1536, 730), developed: false);
    await tester.pump(AppMotion.develop ~/ 2);

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('a12_3_develop_mid_desktop.png'),
    );
    await _frames(tester, AppMotion.develop);
  });

  testWidgets('a12_3_result_total_desktop: total turned, "+7.000" shown', (
    tester,
  ) async {
    final env = await open(tester, const Size(1536, 730));
    await toResult(tester, env);
    await _frames(tester, const Duration(milliseconds: 1950));

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('a12_3_result_total_desktop.png'),
    );
    await _frames(tester, const Duration(seconds: 1));
  });
}
