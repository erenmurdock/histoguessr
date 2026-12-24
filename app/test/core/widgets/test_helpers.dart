import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_theme.dart';
import 'package:histoguessr/core/widgets/input_modality.dart';

Future<void> pumpApp(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(1000, 800),
}) async {
  final previousStrategy = FocusManager.instance.highlightStrategy;
  FocusManager.instance.highlightStrategy =
      FocusHighlightStrategy.alwaysTraditional;
  addTearDown(() => FocusManager.instance.highlightStrategy = previousStrategy);
  InputModality.reset();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Align(alignment: Alignment.topLeft, child: child),
      ),
    ),
  );
}

/// First Container under [root] (the visual box of the component).
Container firstContainer(WidgetTester tester, Finder root) =>
    tester.widget<Container>(
      find.descendant(of: root, matching: find.byType(Container)).first,
    );

BoxDecoration boxDecoration(WidgetTester tester, Finder root) =>
    firstContainer(tester, root).decoration! as BoxDecoration;

Color? borderColorOf(BoxDecoration d) => (d.border as Border?)?.top.color;

TextStyle textStyleOf(WidgetTester tester, String text) =>
    tester.widget<Text>(find.text(text)).style!;

Future<void> hoverOver(WidgetTester tester, Finder finder) async {
  final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await gesture.addPointer(location: Offset.zero);
  addTearDown(gesture.removePointer);
  await tester.pump();
  await gesture.moveTo(tester.getCenter(finder));
  await tester.pump();
}

void expectMinTouchTarget(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(44));
  expect(size.height, greaterThanOrEqualTo(44));
}

Future<void> focusWithKeyboard(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.tab);
  await tester.pump();
}
