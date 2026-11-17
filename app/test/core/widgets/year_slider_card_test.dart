import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/widgets/app_button.dart';
import 'package:histoguessr/core/widgets/year_slider_card.dart';
import 'package:histoguessr/core/year/year_scale.dart';

import 'test_helpers.dart';

const labels = YearSliderLabels(
  title: 'Ne zaman?',
  maxPoints: '5.000 puan',
  sliderHint: 'Yıl kaydırıcısı (yakın dönemler daha geniş)',
  semanticLabel: 'Tahmin edilen yıl',
  bc: 'MÖ',
  ad: 'MS',
  back10: '10 yıl geri',
  back1: '1 yıl geri',
  forward1: '1 yıl ileri',
  forward10: '10 yıl ileri',
);

class _Host extends StatefulWidget {
  const _Host({required this.initial, this.maxYear = 2026});

  final int initial;
  final int maxYear;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late int year = widget.initial;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 520,
    child: YearSliderCard(
      year: year,
      maxYear: widget.maxYear,
      labels: labels,
      onChanged: (y) => setState(() => year = y),
    ),
  );
}

Finder _button(String semantic) => find.bySemanticsLabel(semantic);

AppButton _appButton(WidgetTester tester, String label) =>
    tester.widget<AppButton>(find.widgetWithText(AppButton, label));

const _ring = ValueKey('year-slider-focus-ring');

void main() {
  testWidgets('shows era, year and title texts', (tester) async {
    await pumpApp(tester, const _Host(initial: 1909));
    expect(find.text('Ne zaman?'), findsOneWidget);
    expect(find.text('5.000 puan'), findsOneWidget);
    expect(find.text('MS'), findsOneWidget);
    expect(find.text('1909'), findsWidgets);
  });

  testWidgets('scale labels', (tester) async {
    await pumpApp(tester, const _Host(initial: 1909));
    expect(find.text('MÖ 3000'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
    expect(find.text('1500'), findsOneWidget);
    expect(find.text('1900'), findsOneWidget);
    expect(find.text('2026'), findsOneWidget);
  });

  testWidgets('buttons change the year', (tester) async {
    await pumpApp(tester, const _Host(initial: 1909));
    await tester.tap(find.widgetWithText(AppButton, '+10'));
    await tester.pump();
    expect(find.text('1919'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppButton, '−1'));
    await tester.pump();
    expect(find.text('1918'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppButton, '−10'));
    await tester.pump();
    expect(find.text('1908'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppButton, '+1'));
    await tester.pump();
    expect(find.text('1909'), findsWidgets);
  });

  testWidgets('MS 1 and MÖ 1 are adjacent (no year 0)', (tester) async {
    await pumpApp(tester, const _Host(initial: 1));
    expect(find.text('MS'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppButton, '−1'));
    await tester.pump();
    expect(find.text('MÖ'), findsWidgets);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('0'), findsOneWidget); // only the scale marker
    await tester.tap(find.widgetWithText(AppButton, '+1'));
    await tester.pump();
    expect(find.text('MS'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('buttons clamp and disable at the bounds', (tester) async {
    await pumpApp(tester, const _Host(initial: 2020));
    await tester.tap(find.widgetWithText(AppButton, '+10'));
    await tester.pump();
    expect(find.text('2026'), findsWidgets);
    expect(_appButton(tester, '+1').onPressed, isNull);
    expect(_appButton(tester, '+10').onPressed, isNull);
    expect(_appButton(tester, '−1').onPressed, isNotNull);

    await tester.pumpWidget(const SizedBox());
    await pumpApp(tester, const _Host(initial: -2995));
    await tester.tap(find.widgetWithText(AppButton, '−10'));
    await tester.pump();
    expect(find.text('MÖ'), findsWidgets);
    expect(find.text('3000'), findsWidgets);
    expect(_appButton(tester, '−1').onPressed, isNull);
    expect(_appButton(tester, '−10').onPressed, isNull);
    expect(_appButton(tester, '+1').onPressed, isNotNull);
  });

  testWidgets('arrow keys move by one year', (tester) async {
    await pumpApp(tester, const _Host(initial: 1909));
    final slider = tester.widget<Slider>(find.byType(Slider));
    slider.focusNode!.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(find.text('1910'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(find.text('1908'), findsOneWidget);
  });

  testWidgets('semantics expose label, value and actions', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, const _Host(initial: 1909));
    final node = tester.getSemantics(
      find.bySemanticsLabel('Tahmin edilen yıl'),
    );
    expect(node.value, 'MS 1909');
    expect(node.increasedValue, 'MS 1910');
    expect(node.decreasedValue, 'MS 1908');
    expect(node.getSemanticsData().hasAction(SemanticsAction.increase), isTrue);
    expect(node.getSemanticsData().hasAction(SemanticsAction.decrease), isTrue);
    tester.semantics.increase(find.semantics.byLabel('Tahmin edilen yıl'));
    await tester.pump();
    expect(
      tester.getSemantics(find.bySemanticsLabel('Tahmin edilen yıl')).value,
      'MS 1910',
    );
    expect(_button('10 yıl ileri'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('touch targets are at least 44 px', (tester) async {
    await pumpApp(tester, const _Host(initial: 1909));
    for (final t in ['−10', '−1', '+1', '+10']) {
      expectMinTouchTarget(tester, find.widgetWithText(AppButton, t));
    }
  });

  testWidgets('upper bound follows maxYear', (tester) async {
    await pumpApp(tester, const _Host(initial: 1950, maxYear: 1950));
    expect(find.text('1950'), findsWidgets);
    expect(_appButton(tester, '+1').onPressed, isNull);
  });

  testWidgets('middle scale labels sit under their track point', (
    tester,
  ) async {
    final years = <int>[];
    await pumpApp(
      tester,
      SizedBox(
        width: 520,
        child: YearSliderCard(
          year: 1909,
          maxYear: 2026,
          labels: labels,
          onChanged: years.add,
        ),
      ),
    );
    final sliderRect = tester.getRect(find.byType(Slider));
    // Track = slider width minus the thumb/overlay inset on both sides.
    final trackWidth = sliderRect.width - 2 * 24;
    final scale = YearScale(2026);
    // Tolerance: 2 px expressed in slider position units (0..1000).
    final tolerance = 2 * 1000 / trackWidth;

    for (final (text, index) in [('0', 1), ('1500', 2), ('1900', 3)]) {
      final labelCenter = tester.getCenter(find.text(text));
      years.clear();
      await tester.tapAt(Offset(labelCenter.dx, sliderRect.center.dy));
      await tester.pump();
      expect(years, isNotEmpty, reason: 'tap under "$text"');
      final tapped = scale.yearToPosition(years.last);
      expect(
        (tapped - YearScale.breakPositions[index]).abs(),
        lessThanOrEqualTo(tolerance),
        reason: 'label "$text" is not under its track point',
      );
    }
  });

  testWidgets('edge labels stay flush with the card content', (tester) async {
    await pumpApp(tester, const _Host(initial: 1909));
    final card = tester.getRect(find.byType(YearSliderCard));
    expect(
      tester.getTopLeft(find.text('MÖ 3000')).dx,
      moreOrLessEquals(card.left + 20, epsilon: 1),
    );
    expect(
      tester.getTopRight(find.text('2026')).dx,
      moreOrLessEquals(card.right - 20, epsilon: 1),
    );
  });

  testWidgets('mouse click: no ring, arrows work, first key shows ring', (
    tester,
  ) async {
    await pumpApp(tester, const _Host(initial: 1909));
    final rect = tester.getRect(find.byType(Slider));
    // Real mouse press on the thumb (so the click itself keeps 1900).
    await tester.tapAt(
      Offset(rect.left + 24 + (rect.width - 48) * 0.7, rect.center.dy),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    expect(find.text('1900'), findsWidgets);
    expect(find.byKey(_ring), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(find.text('1901'), findsWidgets);
    expect(find.byKey(_ring), findsOneWidget);
  });

  testWidgets('arrows, up/down and page keys after a mouse click', (
    tester,
  ) async {
    await pumpApp(tester, const _Host(initial: 1909));
    final rect = tester.getRect(find.byType(Slider));
    await tester.tapAt(
      Offset(rect.left + 24 + (rect.width - 48) * 0.7, rect.center.dy),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    for (final (key, expected) in [
      (LogicalKeyboardKey.arrowLeft, '1899'),
      (LogicalKeyboardKey.arrowUp, '1900'),
      (LogicalKeyboardKey.arrowDown, '1899'),
      (LogicalKeyboardKey.pageUp, '1909'),
      (LogicalKeyboardKey.pageDown, '1899'),
    ]) {
      await tester.sendKeyEvent(key);
      await tester.pump();
      expect(find.text(expected), findsWidgets, reason: '$key');
    }
  });

  testWidgets('step button: ring after Tab, gone after a mouse click', (
    tester,
  ) async {
    await pumpApp(tester, const _Host(initial: 1909));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab); // slider
    await tester.sendKeyEvent(LogicalKeyboardKey.tab); // first button
    await tester.pump();
    expect(find.byKey(const ValueKey('focus-ring')), findsOneWidget);
    await tester.tap(
      find.widgetWithText(AppButton, '+1'),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('focus-ring')), findsNothing);
    expect(find.text('1910'), findsWidgets);
  });

  testWidgets('Tab focuses the slider, then arrows work', (tester) async {
    await pumpApp(tester, const _Host(initial: 1909));
    expect(find.byKey(const ValueKey('year-slider-focus-ring')), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(
      find.byKey(const ValueKey('year-slider-focus-ring')),
      findsOneWidget,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(find.text('1910'), findsWidgets);
  });
}
