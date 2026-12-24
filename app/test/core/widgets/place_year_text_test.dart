import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_text_styles.dart';
import 'package:histoguessr/core/widgets/place_year_text.dart';
import 'package:histoguessr/core/year/year_scale.dart';

import '../../helpers/golden_helpers.dart' show loadGoldenFonts;

void main() {
  setUpAll(loadGoldenFonts);

  Future<void> pumpAt(
    WidgetTester tester,
    double width,
    String place,
    String years,
  ) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            child: PlaceYearText(
              place: place,
              years: years,
              yearsKey: const ValueKey('years'),
              style: AppTextStyles.answerTitle,
            ),
          ),
        ),
      ),
    ),
  );

  RenderParagraph yearsParagraph(WidgetTester tester) =>
      tester.renderObject<RenderParagraph>(
        find.descendant(
          of: find.byKey(const ValueKey('years')),
          matching: find.byType(RichText),
        ),
      );

  final ranges = [
    formatYearRange(1870, 1879, bcLabel: 'MÖ', adLabel: 'MS'),
    formatYearRange(-19, 15, bcLabel: 'MÖ', adLabel: 'MS'),
    formatYearRange(-437, -432, bcLabel: 'MÖ', adLabel: 'MS'),
  ];

  for (final years in ranges) {
    testWidgets('"$years" stays on one line in a narrow card', (tester) async {
      for (final width in [180.0, 240.0, 300.0, 460.0]) {
        await pumpAt(tester, width, 'Boğaz kıyısı, Rumeli Hisarı', years);
        final p = yearsParagraph(tester);
        // One line: the paragraph is exactly as tall as a single line.
        final line = p.getMaxIntrinsicHeight(double.infinity);
        expect(p.size.height, closeTo(line, 0.5), reason: 'width $width');
        expect(p.didExceedMaxLines, isFalse);
        expect(tester.takeException(), isNull);
      }
    });
  }

  testWidgets('without a place only the years are shown', (tester) async {
    await pumpAt(tester, 300, '', '1907');
    expect(find.text('1907'), findsOneWidget);
    expect(find.bySemanticsLabel('1907'), findsOneWidget);
  });

  testWidgets('one semantics label for the whole line', (tester) async {
    await pumpAt(tester, 300, 'Galata Köprüsü', '1905');
    expect(find.bySemanticsLabel('Galata Köprüsü · 1905'), findsOneWidget);
  });
}
