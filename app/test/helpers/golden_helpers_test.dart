import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../core/widgets/test_helpers.dart';
import 'golden_helpers.dart';

/// Tests must not leak global focus settings into each other. A test that
/// changes the strategy runs first; the following test checks it was restored.
void main() {
  group('pumpApp restores FocusManager.highlightStrategy', () {
    testWidgets('changes the strategy while running', (tester) async {
      await pumpApp(tester, const SizedBox());
      expect(
        FocusManager.instance.highlightStrategy,
        FocusHighlightStrategy.alwaysTraditional,
      );
    });

    testWidgets('previous test left it as it was', (tester) async {
      expect(
        FocusManager.instance.highlightStrategy,
        FocusHighlightStrategy.automatic,
      );
    });
  });

  group('pumpGolden restores FocusManager.highlightStrategy', () {
    testWidgets('changes the strategy while running', (tester) async {
      await pumpGolden(tester, const SizedBox(), size: const Size(100, 100));
      expect(
        FocusManager.instance.highlightStrategy,
        FocusHighlightStrategy.alwaysTraditional,
      );
    });

    testWidgets('previous test left it as it was', (tester) async {
      expect(
        FocusManager.instance.highlightStrategy,
        FocusHighlightStrategy.automatic,
      );
    });
  });

  testWidgets(
    'golden fonts load (Barlow, Barlow Condensed, InterFallback, Lucide)',
    (tester) async {
      await loadGoldenFonts();
      await loadGoldenFonts(); // idempotent
    },
  );
}
