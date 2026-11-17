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
          'Fraunces',
          FontWeight.w700,
          64,
          1.05,
          -1,
        ),
        'headline1': (
          AppTextStyles.headline1,
          'Fraunces',
          FontWeight.w700,
          48,
          1.1,
          null,
        ),
        'headline2': (
          AppTextStyles.headline2,
          'Fraunces',
          FontWeight.w700,
          40,
          1.15,
          null,
        ),
        'headline3': (
          AppTextStyles.headline3,
          'Fraunces',
          FontWeight.w700,
          32,
          1.2,
          null,
        ),
        'title1': (
          AppTextStyles.title1,
          'Fraunces',
          FontWeight.w700,
          26,
          1.25,
          null,
        ),
        'title2': (
          AppTextStyles.title2,
          'Fraunces',
          FontWeight.w700,
          22,
          1.3,
          null,
        ),
        'title3': (
          AppTextStyles.title3,
          'Fraunces',
          FontWeight.w700,
          20,
          1.3,
          null,
        ),
        'scoreHero': (
          AppTextStyles.scoreHero,
          'Fraunces',
          FontWeight.w700,
          64,
          1.0,
          null,
        ),
        'yearDisplay': (
          AppTextStyles.yearDisplay,
          'Fraunces',
          FontWeight.w700,
          56,
          1.0,
          null,
        ),
        'bodyLarge': (
          AppTextStyles.bodyLarge,
          'Inter',
          FontWeight.w400,
          19,
          1.55,
          null,
        ),
        'body': (AppTextStyles.body, 'Inter', FontWeight.w400, 15, 1.55, null),
        'bodySmall': (
          AppTextStyles.bodySmall,
          'Inter',
          FontWeight.w400,
          13,
          1.5,
          null,
        ),
        'label': (
          AppTextStyles.label,
          'Inter',
          FontWeight.w600,
          14,
          null,
          null,
        ),
        'labelSmall': (
          AppTextStyles.labelSmall,
          'Inter',
          FontWeight.w600,
          13,
          null,
          null,
        ),
        'button': (
          AppTextStyles.button,
          'Inter',
          FontWeight.w700,
          16,
          null,
          null,
        ),
        'caption': (
          AppTextStyles.caption,
          'Inter',
          FontWeight.w400,
          12,
          null,
          null,
        ),
        'overline': (
          AppTextStyles.overline,
          'Inter',
          FontWeight.w700,
          12,
          null,
          1,
        ),
        'tiny': (AppTextStyles.tiny, 'Inter', FontWeight.w500, 11, null, null),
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
