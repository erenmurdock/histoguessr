import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/theme/app_radius.dart';
import 'package:histoguessr/core/theme/app_sizes.dart';
import 'package:histoguessr/core/theme/app_spacing.dart';
import 'package:histoguessr/core/theme/app_text_styles.dart';
import 'package:histoguessr/core/theme/app_theme.dart';

void main() {
  final theme = AppTheme.dark;

  group('AppTheme.dark', () {
    test('is Material 3 and dark', () {
      expect(theme.useMaterial3, isTrue);
      expect(theme.brightness, Brightness.dark);
      expect(theme.colorScheme.brightness, Brightness.dark);
    });

    test('default fontFamily is Inter', () {
      expect(theme.textTheme.bodyMedium?.fontFamily, 'Inter');
      expect(
        ThemeData(fontFamily: AppTextStyles.fontFamilyBody)
            .textTheme
            .bodyMedium
            ?.fontFamily,
        'Inter',
      );
    });

    test('scaffold background and color scheme come from tokens', () {
      expect(theme.scaffoldBackgroundColor, AppColors.background);
      expect(theme.colorScheme.primary, AppColors.accent);
      expect(theme.colorScheme.onPrimary, AppColors.onAccent);
      expect(theme.colorScheme.surface, AppColors.surface);
      expect(theme.colorScheme.onSurface, AppColors.textPrimary);
      expect(theme.colorScheme.error, AppColors.danger);
      expect(theme.colorScheme.outline, AppColors.border);
    });

    test('textTheme maps token styles', () {
      expect(theme.textTheme.displayLarge?.fontSize, 64);
      expect(theme.textTheme.bodyMedium?.fontSize, 15);
      expect(theme.textTheme.labelLarge?.fontWeight, FontWeight.w700);
    });
  });

  group('spacing / radius / sizes', () {
    test('spacing values', () {
      expect(AppSpacing.all, [
        4,
        8,
        10,
        12,
        14,
        16,
        20,
        24,
        28,
        32,
        40,
        48,
        56,
        72,
        80,
      ]);
    });

    test('radius values', () {
      expect(AppRadius.all, [6, 8, 10, 12, 14, 16, 18, 20, 999]);
    });

    test('sizes', () {
      expect(AppSizes.minTouchTarget, 44);
      expect(AppSizes.yearSliderHeight, 28);
      expect(AppSizes.scaleLabelRowHeight, 16);
      expect(AppSizes.maxContentWidth, 1440);
      expect(AppSizes.pagePaddingDesktop, 32);
      expect(AppSizes.pagePaddingMobile, 16);
      expect(AppSizes.buttonHeight44, 44);
      expect(AppSizes.buttonHeight48, 48);
      expect(AppSizes.buttonHeight52, 52);
      expect(AppSizes.buttonHeight56, 56);
    });

    test('breakpoints', () {
      expect(AppSizes.screenSizeForWidth(599), ScreenSize.compact);
      expect(AppSizes.screenSizeForWidth(600), ScreenSize.medium);
      expect(AppSizes.screenSizeForWidth(1023), ScreenSize.medium);
      expect(AppSizes.screenSizeForWidth(1024), ScreenSize.expanded);
    });
  });
}
