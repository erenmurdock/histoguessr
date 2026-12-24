import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/game_error.dart';
import 'package:histoguessr/core/api/models/round_models.dart';
import 'package:histoguessr/core/widgets/app_button.dart';
import 'package:histoguessr/core/widgets/hint_card_tile.dart';

import '../../helpers/fake_game_api.dart';
import '../../helpers/golden_helpers.dart' show loadGoldenFonts;
import '../../helpers/tap_target_audit.dart';
import 'guess_test_app.dart';

/// Desktop guess screen details (A12.2, film + side cards): photo fit,
/// hints panel, inline error strip, tap targets.
void main() {
  setUpAll(loadGoldenFonts);

  late GuessTestEnv env;
  setUp(() => env = GuessTestEnv());

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(1440, 900),
    List<HintCard> hints = const [],
    int imageWidth = 1600,
    int imageHeight = 1067,
  }) async {
    env.api.startRounds.add(
      makeStart(
        makeRound(
          hints: hints,
          imageWidth: imageWidth,
          imageHeight: imageHeight,
          deadline: t0.add(const Duration(seconds: 84)),
        ),
      ),
    );
    await env.pump(tester, size: size);
  }

  String fitLabel(WidgetTester tester) => tester
      .widget<AppButton>(find.byKey(const ValueKey('photo-fit-toggle')))
      .label;

  group('photo fit (cover unless less than 45 % shows)', () {
    testWidgets('3:2 photo at 1440x900 opens in cover; the button toggles', (
      tester,
    ) async {
      await open(tester);
      expect(fitLabel(tester), 'Tamamını gör');
      await tester.tap(find.byKey(const ValueKey('photo-fit-toggle')));
      await tester.pump();
      expect(fitLabel(tester), 'Ekranı kapla');
    });

    testWidgets('portrait photo opens in contain', (tester) async {
      await open(tester, imageWidth: 711);
      expect(fitLabel(tester), 'Ekranı kapla');
    });

    testWidgets('photo buttons: one horizontal row at the bottom left', (
      tester,
    ) async {
      await open(tester);
      final row = tester.getRect(find.byKey(const ValueKey('photo-controls')));
      final photo = tester.getRect(find.byKey(const ValueKey('photo-frame')));
      // 4 px white border + 20 px overlay inset.
      expect(row.left, closeTo(photo.left + 24, 0.5));
      expect(row.bottom, closeTo(photo.bottom - 24, 0.5));
      expect(row.height, 48);
    });
  });

  group('hints panel', () {
    testWidgets('left of the photo, at most 340 wide; collapses and opens', (
      tester,
    ) async {
      await open(tester, hints: [hintCard(1), hintCard(2)]);
      final panel = tester.getRect(find.byKey(const ValueKey('hints-panel')));
      final photo = tester.getRect(find.byKey(const ValueKey('photo-frame')));
      expect(panel.left, closeTo(photo.left + 24, 0.5));
      expect(panel.width, lessThanOrEqualTo(340));
      expect(find.byType(HintCardTile), findsNWidgets(2));

      await tester.tap(find.byKey(const ValueKey('hints-panel-toggle')));
      await tester.pump();
      expect(find.byType(HintCardTile), findsNothing);
      await tester.tap(find.byKey(const ValueKey('hints-panel-toggle')));
      await tester.pump();
      expect(find.byType(HintCardTile), findsNWidgets(2));
    });

    testWidgets('no hints = no panel', (tester) async {
      await open(tester);
      expect(find.byKey(const ValueKey('hints-panel')), findsNothing);
    });

    testWidgets('long hints scroll inside the panel; the page does not', (
      tester,
    ) async {
      final long = [
        for (var n = 1; n <= 3; n++)
          HintCard(
            position: n,
            titleTr: 'Çok uzun bir ipucu başlığı numara $n',
            titleEn: 'x',
            bodyTr: 'Bu ipucunun açıklaması bilerek çok uzun tutuldu; ' * 6,
            bodyEn: 'x',
          ),
      ];
      await open(tester, size: const Size(1366, 650), hints: long);
      expect(tester.takeException(), isNull);
      final panel = tester.getRect(find.byKey(const ValueKey('hints-panel')));
      final controls = tester.getRect(
        find.byKey(const ValueKey('photo-controls')),
      );
      expect(panel.bottom, lessThanOrEqualTo(controls.top));
    });

    testWidgets('narrow window: the hint button is icon only', (tester) async {
      await open(tester, size: const Size(1024, 768));
      final hint = tester.widget<AppButton>(
        find.byKey(const ValueKey('dock-hint')),
      );
      expect(hint.label, isEmpty);
      expect(hint.semanticLabel, 'İpucu aç, 500 puan');
    });
  });

  testWidgets('an action error sits right above the action row', (
    tester,
  ) async {
    await open(tester);
    env.api.reveals.add(const NetworkError());
    await tester.tap(find.byKey(const ValueKey('dock-hint')));
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    final strip = tester.getRect(
      find.byKey(const ValueKey('action-error-strip')),
    );
    final submit = tester.getRect(find.byKey(const ValueKey('dock-submit')));
    expect(strip.bottom, lessThanOrEqualTo(submit.top));
    expect(strip.bottom, greaterThan(submit.top - 20));
  });

  for (final size in const [Size(900, 500), Size(1024, 768), Size(1440, 900)]) {
    testWidgets('tap targets are at least 44 px, '
        '${size.width.toInt()}x${size.height.toInt()}', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, size: size, hints: [hintCard(1)]);
      expect(smallTapTargets(tester), isEmpty);
      handle.dispose();
    });
  }
}
