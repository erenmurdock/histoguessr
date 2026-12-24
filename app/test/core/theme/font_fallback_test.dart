import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_text_styles.dart';

import '../../helpers/golden_helpers.dart';

/// A12.1: Barlow has no Cyrillic or Greek letters; every text style lists
/// the Inter 500 Cyrillic + Greek subset (`InterFallback`) as its fallback.
/// Widths tell which font drew the text: the test font (Ahem) draws every
/// glyph as a square of the font size, real fonts do not.
double _width(String text, TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

void main() {
  setUpAll(loadGoldenFonts);

  // No spaces: the subset has no Latin glyphs, not even the space.
  const cyrillic = 'МоскваЖизнь';
  const greek = 'Αθήναλόγος';
  const latin = 'Pastpin İstanbul ğüşöç';

  const fallbackOnly = TextStyle(
    fontFamily: 'InterFallback',
    fontWeight: FontWeight.w500,
    fontSize: 20,
  );

  for (final entry in {
    'body': AppTextStyles.body,
    'title1': AppTextStyles.title1,
    'button': AppTextStyles.button,
  }.entries) {
    test('${entry.key}: Cyrillic and Greek are drawn by InterFallback', () {
      final style = entry.value.copyWith(fontSize: 20);
      expect(style.fontFamilyFallback, AppTextStyles.fontFamilyFallback);
      for (final text in [cyrillic, greek]) {
        final withFallback = _width(text, style);
        expect(
          withFallback,
          closeTo(_width(text, fallbackOnly), 0.5),
          reason: '$text must come from the fallback font',
        );
        // Without the fallback the glyphs are missing from Barlow and fall to
        // the test font, which gives another width.
        final withoutFallback = _width(
          text,
          style.copyWith(fontFamilyFallback: const []),
        );
        expect((withFallback - withoutFallback).abs(), greaterThan(1));
      }
    });

    test('${entry.key}: Latin and Turkish text never reach the fallback', () {
      final style = entry.value.copyWith(fontSize: 20);
      expect(
        _width(latin, style),
        closeTo(
          _width(latin, style.copyWith(fontFamilyFallback: const [])),
          0.01,
        ),
      );
      // And Barlow really drew it (not the square test font).
      expect(_width(latin, style), lessThan(latin.length * 20 * 0.75));
    });
  }

  test('every text style carries the fallback', () {
    const styles = [
      AppTextStyles.display,
      AppTextStyles.headline1,
      AppTextStyles.title1,
      AppTextStyles.title3,
      AppTextStyles.yearDisplay,
      AppTextStyles.body,
      AppTextStyles.bodySmall,
      AppTextStyles.label,
      AppTextStyles.caption,
      AppTextStyles.tiny,
      AppTextStyles.button,
      AppTextStyles.adminTableHead,
    ];
    for (final s in styles) {
      expect(s.fontFamilyFallback, ['InterFallback']);
    }
  });
}
