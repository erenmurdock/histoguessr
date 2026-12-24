import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/theme/app_text_styles.dart';

void main() {
  // name: (style, family, weight, size, height, letterSpacing)
  final cases =
      <String, (TextStyle, String, FontWeight, double, double?, double?)>{
        'display': (
          AppTextStyles.display,
          'Barlow Condensed',
          FontWeight.w700,
          72,
          1.05,
          -1,
        ),
        'headline1': (
          AppTextStyles.headline1,
          'Barlow Condensed',
          FontWeight.w700,
          54,
          1.1,
          null,
        ),
        'headline2': (
          AppTextStyles.headline2,
          'Barlow Condensed',
          FontWeight.w700,
          46,
          1.15,
          null,
        ),
        'headline3': (
          AppTextStyles.headline3,
          'Barlow Condensed',
          FontWeight.w700,
          36,
          1.2,
          null,
        ),
        'title1': (
          AppTextStyles.title1,
          'Barlow Condensed',
          FontWeight.w700,
          29,
          1.25,
          null,
        ),
        'title2': (
          AppTextStyles.title2,
          'Barlow Condensed',
          FontWeight.w700,
          26,
          1.3,
          null,
        ),
        'title3': (
          AppTextStyles.title3,
          'Barlow Condensed',
          FontWeight.w700,
          24,
          1.3,
          null,
        ),
        'scoreHero': (
          AppTextStyles.scoreHero,
          'Barlow Condensed',
          FontWeight.w700,
          72,
          1.0,
          null,
        ),
        'yearDisplay': (
          AppTextStyles.yearDisplay,
          'Barlow Condensed',
          FontWeight.w700,
          64,
          1.0,
          null,
        ),
        'bodyLarge': (
          AppTextStyles.bodyLarge,
          'Barlow',
          FontWeight.w500,
          20,
          1.55,
          null,
        ),
        'body': (AppTextStyles.body, 'Barlow', FontWeight.w500, 16, 1.55, null),
        'bodySmall': (
          AppTextStyles.bodySmall,
          'Barlow',
          FontWeight.w500,
          15,
          1.5,
          null,
        ),
        'label': (
          AppTextStyles.label,
          'Barlow',
          FontWeight.w600,
          15,
          null,
          null,
        ),
        'labelSmall': (
          AppTextStyles.labelSmall,
          'Barlow',
          FontWeight.w600,
          14,
          null,
          null,
        ),
        'button': (
          AppTextStyles.button,
          'Barlow Condensed',
          FontWeight.w700,
          20,
          null,
          null,
        ),
        'caption': (
          AppTextStyles.caption,
          'Barlow',
          FontWeight.w500,
          13,
          null,
          null,
        ),
        'overline': (
          AppTextStyles.overline,
          'Barlow',
          FontWeight.w700,
          13,
          null,
          1,
        ),
        'tiny': (AppTextStyles.tiny, 'Barlow', FontWeight.w500, 13, null, null),
      };

  group('AppTextStyles', () {
    cases.forEach((name, c) {
      test(name, () {
        final s = c.$1;
        expect(s.fontFamily, c.$2);
        expect(s.fontWeight, c.$3);
        expect(s.fontSize, c.$4);
        expect(s.height, c.$5);
        expect(s.letterSpacing, c.$6);
        expect(s.color, AppColors.textPrimary);
        expect(s.fontFamilyFallback, AppTextStyles.fontFamilyFallback);
      });
    });

    test('yearDisplay uses tabular figures', () {
      expect(
        AppTextStyles.yearDisplay.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
    });

    test('scoreHero uses tabular figures', () {
      expect(
        AppTextStyles.scoreHero.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
    });
  });
}
