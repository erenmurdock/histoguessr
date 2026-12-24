import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/widgets/round_progress_dots.dart';

import 'test_helpers.dart';

Finder _dots(String state) => find.byWidgetPredicate((w) {
  final key = w.key;
  return key is ValueKey<String> && key.value.endsWith('-$state');
});

void main() {
  final cases = <(int total, int current, int done, int upcoming)>[
    (5, 1, 0, 4),
    (5, 3, 2, 2),
    (5, 5, 4, 0),
    (3, 2, 1, 1),
  ];

  for (final (total, current, done, upcoming) in cases) {
    testWidgets('total $total, current $current', (tester) async {
      await pumpApp(
        tester,
        RoundProgressDots(
          total: total,
          current: current,
          semanticLabel: 'Round',
        ),
      );
      expect(_dots('done'), findsNWidgets(done));
      expect(_dots('current'), findsOneWidget);
      expect(_dots('upcoming'), findsNWidgets(upcoming));
    });
  }

  testWidgets('dot size 8, gap 4, colors and current ring', (tester) async {
    await pumpApp(
      tester,
      const RoundProgressDots(total: 3, current: 2, semanticLabel: 'Round'),
    );
    final done = tester.widget<Container>(_dots('done'));
    final current = tester.widget<Container>(_dots('current'));
    final upcoming = tester.widget<Container>(_dots('upcoming'));
    BoxDecoration deco(Container c) => c.decoration! as BoxDecoration;
    expect(deco(done).color, AppColors.accentText);
    expect(deco(done).border, isNull);
    expect(deco(current).color, AppColors.accent);
    expect(deco(current).boxShadow, isNull);
    final ring = (deco(current).border! as Border).top;
    expect(ring.width, 3);
    expect(ring.color, AppColors.accentText);
    expect(deco(upcoming).color, AppColors.inactive);
    expect(tester.getSize(_dots('done')), const Size(8, 8));
    expect(
      tester.getRect(_dots('current')).left -
          tester.getRect(_dots('done')).right,
      4,
    );
  });

  testWidgets('semantics label and value', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(
      tester,
      const RoundProgressDots(total: 5, current: 2, semanticLabel: 'Round'),
    );
    expect(
      tester.getSemantics(find.byType(RoundProgressDots)),
      isSemantics(label: 'Round', value: '2/5'),
    );
    handle.dispose();
  });
}
