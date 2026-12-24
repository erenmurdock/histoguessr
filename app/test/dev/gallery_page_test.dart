import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_theme.dart';
import 'package:histoguessr/core/widgets/app_header.dart';
import 'package:histoguessr/core/widgets/nav_link.dart';
import 'package:histoguessr/dev/gallery/gallery_page.dart';

import '../core/widgets/test_helpers.dart' show hoverOver;

Future<void> _pumpGallery(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(theme: AppTheme.light, home: const GalleryPage()),
  );
  await tester.pumpAndSettle();
}

Finder _title(String title) => find.byKey(ValueKey('section-title-$title'));

Finder _menuLink(String label) => find.widgetWithText(NavLink, label);

double _frameWidth(WidgetTester tester) =>
    tester.getSize(find.byKey(const ValueKey('gallery-frame'))).width;

void main() {
  for (final size in const [Size(1440, 900), Size(390, 800)]) {
    testWidgets('opens without errors or overflow at ${size.width.toInt()}', (
      tester,
    ) async {
      await _pumpGallery(tester, size);
      expect(tester.takeException(), isNull);
      for (final title in GalleryPage.sectionTitles) {
        expect(_title(title), findsOneWidget, reason: title);
      }
    });
  }

  testWidgets('every width mode is free of overflow at 390', (tester) async {
    await _pumpGallery(tester, const Size(390, 800));
    for (final label in ['Masaüstü 1440', 'Mobil 390', 'Tam']) {
      // The width tabs scroll sideways on a narrow window.
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: label);
    }
  });

  testWidgets('width selector changes the content width', (tester) async {
    await _pumpGallery(tester, const Size(1600, 900));
    expect(_frameWidth(tester), 1600); // Tam

    await tester.tap(find.text('Mobil 390'));
    await tester.pumpAndSettle();
    expect(_frameWidth(tester), 390);

    await tester.tap(find.text('Masaüstü 1440'));
    await tester.pumpAndSettle();
    expect(_frameWidth(tester), 1440);

    await tester.tap(find.text('Tam'));
    await tester.pumpAndSettle();
    expect(_frameWidth(tester), 1600);
    expect(tester.takeException(), isNull);
  });

  testWidgets('frame is centered and has a 1px border', (tester) async {
    await _pumpGallery(tester, const Size(1600, 900));
    await tester.tap(find.text('Mobil 390'));
    await tester.pumpAndSettle();
    final rect = tester.getRect(find.byKey(const ValueKey('gallery-frame')));
    expect(rect.center.dx, closeTo(800, 0.5));
    final box = tester.widget<Container>(
      find.byKey(const ValueKey('gallery-frame')),
    );
    final border = (box.decoration! as BoxDecoration).border! as Border;
    expect(border.top.width, 1);
  });

  testWidgets('mobile frame makes AppHeader use compact padding', (
    tester,
  ) async {
    await _pumpGallery(tester, const Size(1600, 900));
    await tester.tap(find.text('Mobil 390'));
    await tester.pumpAndSettle();
    final header = find.byType(AppHeader);
    final container = tester.widget<Container>(
      find.descendant(of: header, matching: find.byType(Container)).first,
    );
    expect(
      container.padding,
      const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('section menu scrolls the section to the top of the page', (
    tester,
  ) async {
    await _pumpGallery(tester, const Size(1440, 900));
    final vertical = find
        .byWidgetPredicate((w) => w is Scrollable && w.axis == Axis.vertical)
        .first;
    final state = tester.state<ScrollableState>(vertical);
    expect(state.position.pixels, 0);
    final pageTop = tester.getTopLeft(vertical).dy;

    // A middle section can be scrolled exactly to the top.
    await tester.tap(_menuLink('Düğmeler'));
    await tester.pumpAndSettle();
    expect(state.position.pixels, greaterThan(0));
    expect(tester.getTopLeft(_title('Düğmeler')).dy - pageTop, lessThan(1));

    // The last section cannot reach the top (end of page) but must be visible.
    await tester.tap(_menuLink('Puan'));
    await tester.pumpAndSettle();
    final puanTop = tester.getTopLeft(_title('Puan')).dy;
    expect(puanTop, greaterThanOrEqualTo(pageTop));
    expect(puanTop, lessThan(900));
    expect(tester.takeException(), isNull);
  });

  testWidgets('hover helper still works with the gallery menu', (tester) async {
    await _pumpGallery(tester, const Size(1440, 900));
    await hoverOver(tester, _menuLink('Düğmeler'));
    expect(tester.takeException(), isNull);
  });
}
