import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/widgets/app_icon_button.dart';

import '../../helpers/fake_game_api.dart';
import 'guess_test_app.dart';

const _panel = ValueKey('map-panel');
const _close = ValueKey('map-panel-close');

Finder _iconButton(String label) => find.byWidgetPredicate(
  (w) => w is AppIconButton && w.semanticLabel == label,
  description: 'AppIconButton "$label"',
);

Finder get _expand => _iconButton('Haritayı büyüt');

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late GuessTestEnv env;

  setUp(() => env = GuessTestEnv());

  Future<void> openPlaying(
    WidgetTester tester, {
    Size size = const Size(1440, 1000),
    DateTime? deadline,
  }) async {
    env.api.startRounds.add(makeStart(makeRound(deadline: deadline)));
    await env.pump(tester, size: size);
  }

  // A12.2: the guessing phase uses the corner map card
  // (test/features/guess/corner_map_test.dart); the enlarged panel below is
  // the round result's until A12.2 (b).

  testWidgets('result map: enlarge opens the panel with the same result '
      'drawing; closing returns to the card', (tester) async {
    await openPlaying(tester);
    await tester.tap(find.byKey(const ValueKey('fake-map')));
    await _settle(tester);
    env.api.guessResults.add(makeResult());
    await tester.tap(buttonLabeled('Tahmin et'));
    await _settle(tester);
    await tester.pump(const Duration(seconds: 2));

    await tester.tap(_expand);
    await _settle(tester);
    expect(find.byKey(_panel), findsOneWidget);
    expect(
      find.byKey(const ValueKey('result-map-placeholder')),
      findsOneWidget,
    );
    final overlay = env.probe.lastConfig!.overlay;
    expect(overlay.isResult, isTrue);
    expect(overlay.linePath, isNotNull);
    expect(find.byKey(const ValueKey('fake-map')), findsOneWidget);

    await tester.tap(find.byKey(_close));
    await _settle(tester);
    expect(find.byKey(_panel), findsNothing);
    expect(find.byKey(const ValueKey('result-map-placeholder')), findsNothing);
    expect(find.byKey(const ValueKey('fake-map')), findsOneWidget);
  });

  group('narrow layout (< 900): the mobile screen has no enlarged panel', () {
    testWidgets('no "enlarge map" button (A9.1a: tabs instead)', (
      tester,
    ) async {
      await openPlaying(tester, size: const Size(800, 900));
      expect(_expand, findsNothing);
      expect(find.byKey(_panel), findsNothing);
      expect(find.byKey(const ValueKey('fake-map')), findsNothing);
    });
  });
}
