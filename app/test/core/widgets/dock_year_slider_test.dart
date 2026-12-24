import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/widgets/dock_year_slider.dart';
import 'package:histoguessr/core/widgets/input_modality.dart';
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
  return (paint.painter! as DockSliderTrackPainter).focusRing;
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

  group('focus ring after mouse / touch use (A12.2, seen in Chrome)', () {
    Future<void> mouseDrag(WidgetTester tester) async {
      final track = find.byKey(const ValueKey('dock-year-slider-track'));
      final g = await tester.startGesture(
        tester.getCenter(track),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      await g.moveBy(const Offset(30, 0));
      await tester.pump();
      await g.up();
      await tester.pump();
    }

    Future<void> focusWithTab(WidgetTester tester) async {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }

    testWidgets('Tab shows it, a mouse drag hides it, and the screenshot '
        'shortcut (Win+Shift+S) does not bring it back', (tester) async {
      await pumpApp(tester, const _Host());
      await focusWithTab(tester);
      expect(_ring(tester), isTrue);

      await mouseDrag(tester);
      expect(_ring(tester), isFalse);

      // Win+Shift+S reaches the page as Meta + Shift + S key-downs.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyS);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyS);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump();
      expect(_ring(tester), isFalse);

      // Modifier / lock keys alone and Ctrl shortcuts do not count either.
      for (final key in [
        LogicalKeyboardKey.shiftLeft,
        LogicalKeyboardKey.controlLeft,
        LogicalKeyboardKey.altLeft,
        LogicalKeyboardKey.metaLeft,
        LogicalKeyboardKey.capsLock,
      ]) {
        await tester.sendKeyEvent(key);
        await tester.pump();
        expect(_ring(tester), isFalse, reason: '$key');
      }
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(_ring(tester), isFalse);

      // A real navigation key does: the arrow moves the year and shows it.
      final before = _year(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(_year(tester), before + 1);
      expect(_ring(tester), isTrue);
    });

    testWidgets('a touch tap hides it', (tester) async {
      await pumpApp(tester, const _Host());
      await focusWithTab(tester);
      expect(_ring(tester), isTrue);
      await tester.tap(find.byKey(const ValueKey('dock-year-slider-track')));
      await tester.pump();
      expect(_ring(tester), isFalse);
    });

    testWidgets('a press Flutter never sees (on the map platform view, '
        'reported by the DOM listener) hides it', (tester) async {
      await pumpApp(tester, const _Host());
      await focusWithTab(tester);
      expect(_ring(tester), isTrue);
      InputModality.pointerPressed();
      await tester.pump();
      expect(_ring(tester), isFalse);
    });

    testWidgets('focus set by code before any input shows it (browser rule '
        'for a fresh page) until the first pointer press', (tester) async {
      final node = FocusNode();
      addTearDown(node.dispose);
      await pumpApp(
        tester,
        ColoredBox(
          color: AppColors.dock,
          child: SizedBox(
            width: 600,
            child: DockYearSlider(
              year: 1900,
              maxYear: 2026,
              labels: _labels,
              focusNode: node,
              onChanged: (_) {},
            ),
          ),
        ),
      );
      node.requestFocus();
      await tester.pump();
      expect(_ring(tester), isTrue);
      await mouseDrag(tester);
      expect(_ring(tester), isFalse);
      // Moving the focus there again by code keeps it hidden.
      node.unfocus();
      await tester.pump();
      node.requestFocus();
      await tester.pump();
      expect(_ring(tester), isFalse);
    });

    test('synthesized key events never count', () {
      const down = KeyDownEvent(
        physicalKey: PhysicalKeyboardKey.arrowRight,
        logicalKey: LogicalKeyboardKey.arrowRight,
        timeStamp: Duration.zero,
        synthesized: true,
      );
      expect(
        InputModality.countsAsKeyboardUse(down, HardwareKeyboard.instance),
        isFalse,
      );
      const real = KeyDownEvent(
        physicalKey: PhysicalKeyboardKey.arrowRight,
        logicalKey: LogicalKeyboardKey.arrowRight,
        timeStamp: Duration.zero,
      );
      expect(
        InputModality.countsAsKeyboardUse(real, HardwareKeyboard.instance),
        isTrue,
      );
    });
  });
}
