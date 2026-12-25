import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_page_theme.dart';
import 'package:histoguessr/core/widgets/film_photo_strip.dart';
import 'package:histoguessr/core/widgets/option_grid.dart';

/// Shared parts of the A12.4b pages.
Widget _page(Widget child, {bool reduce = false}) => MaterialApp(
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
      child: Scaffold(
        body: Align(alignment: Alignment.topLeft, child: child),
      ),
    ),
  ),
);

void main() {
  group('OptionGrid', () {
    List<Widget> tiles(int n, {void Function(int)? onTap}) => [
      for (var i = 0; i < n; i++)
        OptionTile(
          key: ValueKey('t$i'),
          label: 'Seçenek $i',
          selected: i == 0,
          multi: true,
          onTap: () => onTap?.call(i),
        ),
    ];
    Rect rect(WidgetTester t, int i) => t.getRect(find.byKey(ValueKey('t$i')));

    testWidgets('equal cells; a short last row still fills the width', (
      tester,
    ) async {
      final taps = <int>[];
      await tester.pumpWidget(
        _page(
          SizedBox(
            width: 600,
            child: OptionGrid(columns: 3, children: tiles(5, onTap: taps.add)),
          ),
        ),
      );
      expect(rect(tester, 0).width, moreOrLessEquals(rect(tester, 2).width));
      expect(rect(tester, 3).width, greaterThan(rect(tester, 0).width));
      expect(rect(tester, 2).right, moreOrLessEquals(600));
      expect(rect(tester, 4).right, moreOrLessEquals(600));
      for (var i = 0; i < 5; i++) {
        expect(rect(tester, i).height, greaterThanOrEqualTo(44));
      }
      await tester.tap(find.text('Seçenek 4'));
      expect(taps, [4]);
    });

    testWidgets('fill: the rows share the whole height', (tester) async {
      await tester.pumpWidget(
        _page(
          SizedBox(
            width: 600,
            height: 400,
            child: OptionGrid(columns: 2, fill: true, children: tiles(4)),
          ),
        ),
      );
      expect(rect(tester, 3).bottom, moreOrLessEquals(400));
      expect(rect(tester, 0).height, moreOrLessEquals(rect(tester, 3).height));
    });

    testWidgets('multi tiles are toggles, single tiles radio buttons', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _page(
          SizedBox(
            width: 400,
            child: OptionGrid(
              columns: 2,
              children: [
                OptionTile(
                  label: 'Antik',
                  selected: true,
                  multi: true,
                  onTap: () {},
                ),
                OptionTile(label: 'Dünya', selected: true, onTap: () {}),
              ],
            ),
          ),
        ),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Antik')),
        isSemantics(hasToggledState: true, isToggled: true),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Dünya')),
        isSemantics(isInMutuallyExclusiveGroup: true),
      );
      handle.dispose();
    });
  });

  group('FilmPhotoStrip', () {
    double x(WidgetTester t) =>
        t.getTopLeft(find.byType(ShowPhotoFrame).first).dx;

    testWidgets('runs to the left', (tester) async {
      await tester.pumpWidget(_page(const FilmPhotoStrip()));
      final before = x(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(x(tester), lessThan(before));
      expect(
        tester.getSize(find.byType(FilmPhotoStrip)).height,
        AppPageSizes.playStripHeight,
      );
    });

    testWidgets('stands still with reduced motion', (tester) async {
      await tester.pumpWidget(_page(const FilmPhotoStrip(), reduce: true));
      final before = x(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(x(tester), before);
    });
  });
}
