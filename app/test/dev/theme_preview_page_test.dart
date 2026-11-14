import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_theme.dart';
import 'package:histoguessr/dev/theme_preview_page.dart';

void main() {
  testWidgets('ThemePreviewPage opens without errors', (tester) async {
    tester.view.physicalSize = const Size(1400, 12000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.dark, home: const ThemePreviewPage()),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('Theme Preview'), findsOneWidget);
    expect(find.text('accent'), findsOneWidget);
    expect(find.text('#E3A945'), findsWidgets);
  });
}
