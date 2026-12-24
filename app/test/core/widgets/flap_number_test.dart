import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_motion.dart';
import 'package:histoguessr/core/widgets/flap_number.dart';

import 'test_helpers.dart';

final _value = ValueNotifier<String>('');

Widget _board(String text, {int minSlots = 4, bool reduce = false}) {
  _value.value = text;
  final board = Center(
    child: ValueListenableBuilder<String>(
      valueListenable: _value,
      builder: (context, v, _) =>
          FlapNumber(text: v, minSlots: minSlots, semanticLabel: 'Yıl $v'),
    ),
  );
  if (!reduce) return board;
  return Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: true),
      child: board,
    ),
  );
}

/// Leaves that are mid-turn (a Transform in their subtree).
int _turning(WidgetTester tester) => find
    .descendant(
      of: find.byType(FlapNumber),
      matching: find.byWidgetPredicate(
        (w) => w is Transform && w.transform.storage[6] != 0,
      ),
    )
    .evaluate()
    .length;

List<String> _shown(WidgetTester tester) => [
  for (var i = 0; i < 8; i++)
    if (find.byKey(ValueKey('flap-leaf-$i')).evaluate().isNotEmpty)
      tester
              .widgetList<Text>(
                find.descendant(
                  of: find.byKey(ValueKey('flap-leaf-$i')),
                  matching: find.byType(Text),
                ),
              )
              .single
              .data ??
          '',
];

void main() {
  test('slots pad on the left with blank leaves', () {
    expect(flapSlots('1909', 4), ['1', '9', '0', '9']);
    expect(flapSlots('500', 4), ['', '5', '0', '0']);
    expect(flapSlots('5', 4), ['', '', '', '5']);
    expect(flapSlots('7.590', 4), ['7', '.', '5', '9', '0']);
    expect(flapSlots('0', 6), ['', '', '', '', '', '0']);
    expect(flapSlots('0:48', 3), ['0', ':', '4', '8']);
  });

  testWidgets('a short year keeps four leaves, the first ones blank', (
    tester,
  ) async {
    await pumpApp(tester, _board('500'));
    expect(_shown(tester), ['', '5', '0', '0']);
    expect(find.byKey(const ValueKey('flap-leaf-0')), findsOneWidget);
  });

  testWidgets('a BC year shows its number (era is outside the board)', (
    tester,
  ) async {
    await pumpApp(tester, _board('3000'));
    expect(_shown(tester), ['3', '0', '0', '0']);
    _value.value = '44';
    await tester.pumpAndSettle();
    expect(_shown(tester), ['', '', '4', '4']);
  });

  testWidgets('only the changed digit turns', (tester) async {
    await pumpApp(tester, _board('1909'));
    expect(_turning(tester), 0);
    _value.value = '1910';
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    // 1909 -> 1910: the tens and units change, the 1 and 9 stay.
    expect(_turning(tester), 2);
    await tester.pump(AppMotion.flapTurn);
    expect(_turning(tester), 0);
    expect(_shown(tester), ['1', '9', '1', '0']);
  });

  testWidgets('fast changes do not pile up: the newest value shows', (
    tester,
  ) async {
    await pumpApp(tester, _board('1900'));
    for (final y in ['1901', '1902', '1903', '1904', '1905']) {
      _value.value = y;
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(_shown(tester), ['1', '9', '0', '5']);
    // A leaf hit while turning stops on the newest value: nothing is left to
    // play once the last change's turn ends.
    await tester.pump(AppMotion.flapTurn + const Duration(milliseconds: 1));
    expect(_turning(tester), 0);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('reduced motion: no turn at all', (tester) async {
    await pumpApp(tester, _board('1909', reduce: true));
    _value.value = '1910';
    await tester.pump();
    expect(_turning(tester), 0);
    expect(tester.hasRunningAnimations, isFalse);
    expect(_shown(tester), ['1', '9', '1', '0']);
  });

  testWidgets('one Semantics label for the whole board', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, _board('1909'));
    expect(find.bySemanticsLabel('Yıl 1909'), findsOneWidget);
    expect(find.bySemanticsLabel('9'), findsNothing);
    handle.dispose();
  });
}
