import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/storage/image_url_builder.dart';
import 'package:histoguessr/core/theme/app_theme.dart';
import 'package:histoguessr/dev/storage/storage_check_page.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget page) async {
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: page));
  }

  testWidgets('shows the config error when the base address is missing', (
    tester,
  ) async {
    await pump(tester, const StorageCheckPage());
    expect(find.byKey(const ValueKey('storage-config-error')), findsOneWidget);
    expect(find.textContaining('R2_PUBLIC_BASE_URL'), findsWidgets);
  });

  testWidgets('shows both variant addresses and a load error on failure', (
    tester,
  ) async {
    await pump(
      tester,
      StorageCheckPage(builder: ImageUrlBuilder('https://example.invalid')),
    );
    await tester.pumpAndSettle();
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is SelectableText &&
            w.data ==
                'https://example.invalid/full/${StorageCheckPage.defaultTestKey}',
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is SelectableText &&
            w.data ==
                'https://example.invalid/thumb/${StorageCheckPage.defaultTestKey}',
      ),
      findsOneWidget,
    );
    // Tests block real HTTP, so the load fails and the error must be visible.
    expect(find.byKey(const ValueKey('storage-error-full')), findsOneWidget);
    expect(find.byKey(const ValueKey('storage-error-thumb')), findsOneWidget);
  });
}
