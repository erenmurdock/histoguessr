import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/widgets.dart'
    show Offset, Scrollable, ScrollableState, Size, ValueKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/models/guess_models.dart';

import '../../helpers/fake_game_api.dart';
import '../../helpers/golden_helpers.dart' show loadGoldenFonts;
import 'game_over_test_env.dart';

/// A12.4d: on desktop browsers the story dialog's scrollbar looked for its
/// position in the route's primary controller, which nothing is attached to:
/// "The Scrollbar's ScrollController has no ScrollPosition attached."
void main() {
  setUpAll(loadGoldenFonts);

  Future<GameOverEnv> open(WidgetTester tester, Size size, String text) async {
    final env = GameOverEnv()..gameIsOver();
    env.api.summary = makeFinishedGame(
      total: 27000,
      rounds: [
        for (var n = 1; n <= 5; n++)
          makeFinishedRound(
            number: n,
            titleTr: 'Kare $n',
            story: RoundStory(tr: text),
          ),
      ],
    );
    await env.open(tester, size: size);
    return env;
  }

  Future<void> wheel(WidgetTester tester, Offset at, double dy) async {
    final pointer = TestPointer(7, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(pointer.hover(at));
    await tester.sendEventToBinding(
      PointerScrollEvent(position: at, scrollDelta: Offset(0, dy)),
    );
    await tester.pump();
  }

  for (final size in const [
    Size(390, 844),
    Size(390, 664),
    Size(1536, 730),
    Size(1920, 910),
  ]) {
    for (final (name, text) in [
      ('short', 'Kısa hikâye.'),
      ('long', 'Uzun bir hikâye cümlesi. ' * 80),
    ]) {
      testWidgets('wheel, open a $name story, wait: no scrollbar error, '
          '${size.width.round()}x${size.height.round()}', (tester) async {
        await open(tester, size, text);
        await wheel(tester, Offset(size.width / 2, size.height / 2), 60);
        final link = find.text('Hikâyesi').first;
        await tester.ensureVisible(link);
        await tester.pump();
        await tester.tap(link);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        final dialog = find.byKey(const ValueKey('story-dialog-scroll'));
        expect(dialog, findsOneWidget);
        final position = tester
            .state<ScrollableState>(
              find.descendant(of: dialog, matching: find.byType(Scrollable)),
            )
            .position;
        await wheel(tester, tester.getCenter(dialog), 80);
        if (name == 'long') expect(position.pixels, greaterThan(0));
        // The page's scrollbar timer (600 ms) and its fade-out run while
        // the dialog is open, then the dialog's own.
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(const ValueKey('story-dialog-close')));
        await tester.pumpAndSettle();
        expect(dialog, findsNothing);
        expect(tester.takeException(), isNull);
      }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
    }
  }
}
