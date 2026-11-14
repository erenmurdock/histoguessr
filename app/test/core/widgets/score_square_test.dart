import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/widgets/score_square.dart';

import 'test_helpers.dart';

void main() {
  final root = find.byType(ScoreSquare);

  final cases = <int, Color>{
    0: AppColors.scoreNone,
    999: AppColors.scoreNone,
    1000: AppColors.scoreLow,
    2499: AppColors.scoreLow,
    2500: AppColors.scoreMid,
    3999: AppColors.scoreMid,
    4000: AppColors.scoreHigh,
    5000: AppColors.scoreHigh,
  };

  cases.forEach((score, color) {
    testWidgets('score $score uses its level color', (tester) async {
      await pumpApp(tester, ScoreSquare(score: score, semanticLabel: 's'));
      expect(boxDecoration(tester, root).color, color);
    });
  });

  testWidgets('sizes 36 and 40, radius 8', (tester) async {
    await pumpApp(tester, const ScoreSquare(score: 4000, semanticLabel: 's'));
    expect(tester.getSize(root), const Size(36, 36));
    expect(boxDecoration(tester, root).borderRadius, BorderRadius.circular(8));
    await pumpApp(
      tester,
      const ScoreSquare(score: 4000, size: 40, semanticLabel: 's'),
    );
    expect(tester.getSize(root), const Size(40, 40));
  });

  test('other sizes are rejected', () {
    expect(
      () => ScoreSquare(score: 1, size: 30, semanticLabel: 's'),
      throwsAssertionError,
    );
  });

  testWidgets('semantics label', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(
      tester,
      const ScoreSquare(score: 4000, semanticLabel: 'Round 1'),
    );
    expect(tester.getSemantics(root), isSemantics(label: 'Round 1'));
    handle.dispose();
  });
}
