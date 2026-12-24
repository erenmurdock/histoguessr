import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/widgets/app_icon_button.dart';

import '../../helpers/fake_game_api.dart';
import 'guess_test_app.dart';

/// A new round starts from a clean view: the map camera is sent back to the
/// opening view, the enlarged map is closed (A12.2), the photo zoom is back
/// to the opening fit and no hint of the old round is shown.
Finder _iconButton(String label) => find.byWidgetPredicate(
  (w) => w is AppIconButton && w.semanticLabel == label,
  description: 'AppIconButton "$label"',
);

Future<void> _frames(WidgetTester tester, [int n = 6]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late GuessTestEnv env;

  setUp(() => env = GuessTestEnv());

  testWidgets('next round: camera reset, panel closed, photo + hints clean', (
    tester,
  ) async {
    env.api.startRounds.add(makeStart(makeRound(hints: [hintCard(1)])));
    await env.pump(tester);
    expect(find.text('Gövde 1'), findsOneWidget);
    expect(env.probe.cameraResets, 0, reason: 'the first round opens as is');

    // Round 1: zoom the photo, enlarge the map.
    final viewer = find.descendant(
      of: find.byKey(const ValueKey('photo-round-1')),
      matching: find.byType(InteractiveViewer),
    );
    final opening = Matrix4.copy(
      tester.widget<InteractiveViewer>(viewer).transformationController!.value,
    );
    await tester.tap(_iconButton('Fotoğrafı yakınlaştır'));
    await tester.pump();
    expect(
      tester.widget<InteractiveViewer>(viewer).transformationController!.value,
      isNot(opening),
    );
    await tester.tap(find.byKey(const ValueKey('map-enlarge')));
    await _frames(tester);
    expect(find.byKey(const ValueKey('enlarged-map')), findsOneWidget);

    // Pin, submit, result.
    await tester.tap(find.byKey(const ValueKey('fake-map')));
    await tester.pump(const Duration(milliseconds: 10));
    env.api.guessResults.add(makeResult());
    await tester.tap(buttonLabeled('Tahmin et'));
    await _frames(tester, 20);
    // The result shows the round's hints from the answer card's button.
    await tester.tap(find.byKey(const ValueKey('answer-hints-button')));
    await tester.pump();
    expect(find.text('Gövde 1'), findsOneWidget, reason: 'result keeps hints');
    final resetsBefore = env.probe.cameraResets;

    // The submit closed the enlarged map; the player opens it again.
    expect(find.byKey(const ValueKey('enlarged-map')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('map-enlarge')));
    await _frames(tester);
    expect(find.byKey(const ValueKey('enlarged-map')), findsOneWidget);

    env.api.startRounds.add(
      makeStart(
        makeRound(id: 'round-2', number: 2),
        game: makeGame(total: 7000, played: 1),
      ),
    );
    await tester.tap(buttonLabeled('Sonraki tur'));
    await _frames(tester, 10);

    expect(find.text('Ne zaman?'), findsOneWidget);
    expect(
      env.probe.cameraResets,
      greaterThan(resetsBefore),
      reason: 'camera goes back to the opening view',
    );
    expect(env.probe.cameraResets - resetsBefore, 1);
    expect(find.byKey(const ValueKey('enlarged-map')), findsNothing);
    expect(find.text('Gövde 1'), findsNothing, reason: 'hint list is empty');
    final viewer2 = find.descendant(
      of: find.byKey(const ValueKey('photo-round-2')),
      matching: find.byType(InteractiveViewer),
    );
    expect(
      tester.widget<InteractiveViewer>(viewer2).transformationController!.value,
      opening,
      reason: 'photo zoom is back to the opening fit',
    );
    expect(env.probe.lastConfig!.overlay.isResult, isFalse);
  });
}
