import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_page_theme.dart';
import 'package:histoguessr/core/widgets/option_grid.dart';

import '../../helpers/golden_helpers.dart' show loadGoldenFonts;
import 'play_setup_test_env.dart';

/// Problems of one drawn text: a word on two lines, or text cut off.
List<String> textProblems(RenderParagraph p) {
  final text = p.text.toPlainText();
  final problems = <String>[];
  for (final word in RegExp(r'[^ ]+').allMatches(text)) {
    final lines = {
      for (final box in p.getBoxesForSelection(
        TextSelection(baseOffset: word.start, extentOffset: word.end),
      ))
        box.top.round(),
    };
    if (lines.length != 1) problems.add('"$text": "${word[0]}" is broken');
  }
  if (p.didExceedMaxLines) problems.add('"$text" is cut off');
  return problems;
}

void main() {
  setUpAll(loadGoldenFonts);

  for (final locale in const [Locale('tr'), Locale('en')]) {
    for (final size in const [
      Size(360, 740),
      Size(375, 667),
      Size(379, 740),
      Size(380, 740),
      Size(390, 844),
      Size(900, 650),
      Size(900, 800),
      Size(1024, 768),
      Size(1280, 720),
      Size(1280, 1000),
      Size(1340, 1000),
      Size(1366, 768),
      Size(1440, 900),
      Size(1536, 730),
      Size(1920, 910),
      Size(1920, 1080),
    ]) {
      testWidgets('${locale.languageCode} ${size.width.toInt()}×'
          '${size.height.toInt()}: whole words, one size per row', (
        tester,
      ) async {
        await PlayEnv(locale: locale).open(tester, size: size);
        expect(tester.takeException(), isNull);

        final tiles = find.byType(OptionTile);
        // 7 eras, 8 regions, 3 kinds, 4 times.
        expect(tiles, findsNWidgets(22));
        final problems = <String>[];
        final rowSizes = <int, List<double>>{};
        for (final element in tiles.evaluate()) {
          final tile = element.widget as OptionTile;
          final box = tester.getRect(find.byWidget(tile));
          for (final text
              in find
                  .descendant(
                    of: find.byWidget(tile),
                    matching: find.byType(RichText),
                  )
                  .evaluate()) {
            final p = text.renderObject! as RenderParagraph;
            problems.addAll(textProblems(p));
            final drawn = MatrixUtils.transformRect(
              p.getTransformTo(null),
              Offset.zero & p.size,
            );
            if (!box.inflate(0.01).contains(drawn.topLeft) ||
                !box.inflate(0.01).contains(drawn.bottomRight)) {
              problems.add('"${tile.label}" leaves its tile');
            }
            if (p.text.toPlainText() != tile.label) continue;
            final fontSize = tile.fontSize * drawn.width / p.size.width;
            if (fontSize < AppPageSizes.tileTextMin - 0.01) {
              problems.add('"${tile.label}" is drawn at $fontSize');
            }
            (rowSizes[box.top.round()] ??= []).add(fontSize);
          }
        }
        expect(problems, isEmpty);
        for (final sizes in rowSizes.values) {
          expect(sizes, everyElement(closeTo(sizes.first, 0.05)));
        }
      });
    }
  }

  testWidgets('360×740: every row of regions fills the width', (tester) async {
    await PlayEnv().open(tester, size: const Size(360, 740));
    final rows = <double, List<Rect>>{};
    for (final label in const [
      'Dünya',
      'Türkiye',
      'Avrupa',
      'Orta Doğu',
      'Asya',
      'Afrika',
      'Amerika',
      'Okyanusya',
    ]) {
      final rect = tester.getRect(find.widgetWithText(OptionTile, label));
      (rows[rect.top] ??= []).add(rect);
    }
    expect(rows.values.map((r) => r.length), [3, 3, 2]);
    for (final row in rows.values) {
      expect(row.first.left, AppPageSizes.sidePhone);
      expect(row.last.right, closeTo(360 - AppPageSizes.sidePhone, 0.01));
      expect(row.last.width, closeTo(row.first.width, 0.01));
    }
  });
}
