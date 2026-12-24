import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/widgets/score_bar.dart';

import 'test_helpers.dart';

Widget _bar({required num value, num max = 5000, double height = 8}) =>
    SizedBox(
      width: 200,
      child: ScoreBar(
        value: value,
        max: max,
        height: height,
        semanticLabel: 'Year score',
      ),
    );

void main() {
  final fill = find.byKey(const ValueKey('score-bar-fill'));

  group('ratio', () {
    test('clamps to 0..1', () {
      expect(ScoreBar.ratio(-100, 5000), 0);
      expect(ScoreBar.ratio(0, 5000), 0);
      expect(ScoreBar.ratio(2500, 5000), 0.5);
      expect(ScoreBar.ratio(5000, 5000), 1);
      expect(ScoreBar.ratio(9000, 5000), 1);
    });

    test('non-positive max gives 0', () {
      expect(ScoreBar.ratio(10, 0), 0);
      expect(ScoreBar.ratio(10, -5), 0);
    });
  });

  testWidgets('fill width follows the value', (tester) async {
    await pumpApp(tester, _bar(value: 2500));
    expect(tester.getSize(fill).width, 100);
  });

  testWidgets('negative value draws an empty bar', (tester) async {
    await pumpApp(tester, _bar(value: -300));
    expect(tester.getSize(fill).width, 0);
  });

  testWidgets('value above max draws a full bar', (tester) async {
    await pumpApp(tester, _bar(value: 7000));
    expect(tester.getSize(fill).width, 200);
  });

  testWidgets('custom max', (tester) async {
    await pumpApp(tester, _bar(value: 50, max: 100));
    expect(tester.getSize(fill).width, 100);
  });

  testWidgets('track: height 8 or 6, pill, border color; fill accentText', (
    tester,
  ) async {
    await pumpApp(tester, _bar(value: 1000));
    expect(tester.getSize(find.byType(ScoreBar)).height, 8);
    final track = boxDecoration(tester, find.byType(ScoreBar));
    expect(track.color, AppColors.border);
    expect(track.borderRadius, BorderRadius.circular(999));
    final f = tester.widget<DecoratedBox>(fill).decoration as BoxDecoration;
    expect(f.color, AppColors.accentText);
    expect(f.borderRadius, BorderRadius.circular(999));

    await pumpApp(tester, _bar(value: 1000, height: 6));
    expect(tester.getSize(find.byType(ScoreBar)).height, 6);
  });

  testWidgets('semantics label and value', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, _bar(value: 3200));
    expect(
      tester.getSemantics(find.byType(ScoreBar)),
      isSemantics(label: 'Year score', value: '3200/5000'),
    );
    handle.dispose();
  });
}
