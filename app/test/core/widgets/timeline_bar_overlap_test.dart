import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_theme.dart';
import 'package:histoguessr/core/widgets/round_result_cards.dart';
import 'package:histoguessr/core/year/timeline_layout.dart';

import '../../helpers/golden_helpers.dart' show loadGoldenFonts;

String _fmt(int y) => y <= 0 ? 'MÖ ${1 - y}' : 'MS $y';

Future<void> _pump(
  WidgetTester tester, {
  required int? guess,
  required int answer,
  int? answerMax,
  double width = 338,
}) async {
  final max = answerMax ?? answer;
  final layout = TimelineLayout.compute(
    guessYear: guess,
    answerMin: answer,
    answerMax: max,
  );
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: width,
            child: TimelineBar(
              layout: layout,
              texts: TimelineTexts(
                guessCaption: 'Tahmin',
                actualCaption: 'Gerçek',
                guessYear: guess == null ? null : _fmt(guess),
                actualYear: answer == max
                    ? _fmt(answer)
                    : '${_fmt(answer)} – ${_fmt(max)}',
                axisStart: _fmt(layout.axisMin),
                axisEnd: _fmt(layout.axisMax),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Every Text inside the bar, as measured rectangles.
List<(String, Rect)> _textRects(WidgetTester tester) {
  final texts = find.descendant(
    of: find.byType(TimelineBar),
    matching: find.byType(Text),
  );
  return [
    for (final e in texts.evaluate())
      (
        (e.widget as Text).data!,
        tester.getRect(find.byElementPredicate((x) => x == e)),
      ),
  ];
}

void _expectNoOverlap(WidgetTester tester) {
  final rects = _textRects(tester);
  final bar = tester.getRect(find.byType(TimelineBar));
  for (final r in rects) {
    expect(r.$2.left, greaterThanOrEqualTo(bar.left - 0.5), reason: r.$1);
    expect(r.$2.right, lessThanOrEqualTo(bar.right + 0.5), reason: r.$1);
  }
  for (var i = 0; i < rects.length; i++) {
    for (var j = i + 1; j < rects.length; j++) {
      expect(
        rects[i].$2.overlaps(rects[j].$2),
        isFalse,
        reason:
            '"${rects[i].$1}" ${rects[i].$2} overlaps "${rects[j].$1}" ${rects[j].$2}',
      );
    }
  }
}

void main() {
  setUpAll(loadGoldenFonts);

  final cases = <String, (int?, int, int?)>{
    '1902 / 1905': (1902, 1905, null),
    '1900 / 1900 (exact)': (1900, 1900, null),
    '1902 / 1903': (1902, 1903, null),
    'MÖ 500 / MS 100': (-499, 100, null),
    '1904 / 1905': (1904, 1905, null),
    'range with guess inside': (1905, 1900, 1910),
    'far apart': (905, 1905, null),
    'no guess': (null, 1905, null),
  };

  cases.forEach((name, c) {
    for (final width in [338.0, 260.0]) {
      testWidgets('$name @${width.toInt()}: no text rectangles overlap', (
        tester,
      ) async {
        await _pump(
          tester,
          guess: c.$1,
          answer: c.$2,
          answerMax: c.$3,
          width: width,
        );
        expect(tester.takeException(), isNull);
        _expectNoOverlap(tester);
      });
    }
  });

  testWidgets('exact hit: one label, no double captions or years', (
    tester,
  ) async {
    await _pump(tester, guess: 1900, answer: 1900);
    expect(find.text('Gerçek'), findsOneWidget);
    expect(find.text('Tahmin'), findsNothing);
    expect(find.text('MS 1900'), findsOneWidget);
    // the guess marker is still there, under the actual one
    expect(find.byKey(const ValueKey('timeline-guess')), findsOneWidget);
    final guess = tester.getCenter(
      find.byKey(const ValueKey('timeline-guess')),
    );
    final actual = tester.getCenter(
      find.byKey(const ValueKey('timeline-actual')),
    );
    expect(guess, actual);
  });

  testWidgets('markers stay on their years while labels move apart', (
    tester,
  ) async {
    await _pump(tester, guess: 1902, answer: 1903);
    final layout = TimelineLayout.compute(
      guessYear: 1902,
      answerMin: 1903,
      answerMax: 1903,
    );
    final bar = tester.getRect(find.byType(TimelineBar));
    final guess = tester.getCenter(
      find.byKey(const ValueKey('timeline-guess')),
    );
    final actual = tester.getCenter(
      find.byKey(const ValueKey('timeline-actual')),
    );
    expect(guess.dx - bar.left, closeTo(layout.guessRatio! * bar.width, 0.5));
    expect(actual.dx - bar.left, closeTo(layout.answerRatio * bar.width, 0.5));
    // the label of the guess is left of the label of the answer
    expect(
      tester.getCenter(find.text('MS 1902')).dx,
      lessThan(tester.getCenter(find.text('MS 1903')).dx),
    );
  });

  testWidgets('an axis end label that would touch a marker year is hidden', (
    tester,
  ) async {
    // Narrow bar: a marker year label reaches the axis end label.
    await _pump(tester, guess: 1902, answer: 1905, width: 150);
    expect(tester.takeException(), isNull);
    _expectNoOverlap(tester);
  });
}
