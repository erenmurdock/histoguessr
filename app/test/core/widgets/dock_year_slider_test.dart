import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/widgets/dock_year_slider.dart';
import 'package:histoguessr/core/widgets/year_slider_card.dart';

import 'test_helpers.dart';

const _labels = YearSliderLabels(
  title: 'Ne zaman?',
  maxPoints: '5.000 puan',
  sliderHint: 'Yıl kaydırıcısı',
  semanticLabel: 'Tahmin edilen yıl',
  bc: 'MÖ',
  ad: 'MS',
  back10: '10 yıl geri',
  back1: '1 yıl geri',
  forward1: '1 yıl ileri',
  forward10: '10 yıl ileri',
);

class _Host extends StatefulWidget {
  const _Host();
  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  int year = 1900;
  @override
  Widget build(BuildContext context) => ColoredBox(
    color: AppColors.dock,
    child: Center(
      child: SizedBox(
        width: 600,
        child: DockYearSlider(
          year: year,
          maxYear: 2026,
          labels: _labels,
          onChanged: (y) => setState(() => year = y),
        ),
      ),
    ),
  );
}

int _year(WidgetTester tester) =>
    tester.state<_HostState>(find.byType(_Host)).year;

/// The painter draws a focus ring when its flag is set.
bool _ring(WidgetTester tester) {
  final paint = tester.widget<CustomPaint>(
    find.byKey(const ValueKey('dock-year-slider-paint')),
  );
  // ignore: invalid_use_of_protected_member
  return (paint.painter as dynamic).focusRing as bool;
}

void main() {
  testWidgets('dragging with the mouse moves the year and never shows the '
      'focus frame', (tester) async {
    await pumpApp(tester, const _Host());
    final track = find.byKey(const ValueKey('dock-year-slider-track'));
    final gesture = await tester.startGesture(
      tester.getCenter(track),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    for (var i = 0; i < 5; i++) {
      await gesture.moveBy(const Offset(20, 0));
      await tester.pump();
    }
    expect(_ring(tester), isFalse);
    await gesture.up();
    await tester.pump();
    expect(_year(tester), isNot(1900));
    // The slider holds the focus (arrow keys work after a click) ...
    expect(_ring(tester), isFalse);
    final before = _year(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(_year(tester), before + 1);
    // ... and the frame comes back with the keyboard.
    expect(_ring(tester), isTrue);
  });

  testWidgets('Tab focus shows the frame; keys step by 1 and 10', (
    tester,
  ) async {
    await pumpApp(tester, const _Host());
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(_ring(tester), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(_year(tester), 1899);
    await tester.sendKeyEvent(LogicalKeyboardKey.pageUp);
    await tester.pump();
    expect(_year(tester), 1909);
  });

  testWidgets('scale labels and Semantics', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, const _Host());
    for (final t in ['MÖ 3000', '0', '1500', '1900', '2026']) {
      expect(find.text(t), findsOneWidget);
    }
    final node = tester.getSemantics(find.byType(DockYearSlider));
    expect(node.label, 'Tahmin edilen yıl');
    expect(node.value, 'MS 1900');
    handle.dispose();
  });

  test('ruler: five majors at the scale breaks', () {
    final majors = [
      for (final (t, major) in dockRulerTicks())
        if (major) t,
    ];
    expect(majors, [0, 0.2, 0.45, 0.7, 1.0]);
  });
}
