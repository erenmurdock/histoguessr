import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_text_styles.dart';

abstract final class AppTheme {
  static const ColorScheme _colorScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: AppColors.accent,
    onPrimary: AppColors.onAccent,
    secondary: AppColors.accentLight,
    onSecondary: AppColors.onAccent,
    error: AppColors.danger,
    onError: AppColors.onAccent,
    surface: AppColors.surface,
    onSurface: AppColors.textPrimary,
    onSurfaceVariant: AppColors.textSecondary,
    surfaceContainerHighest: AppColors.surfaceRaised,
    outline: AppColors.border,
    outlineVariant: AppColors.borderStrong,
  );

  static const TextTheme _textTheme = TextTheme(
    displayLarge: AppTextStyles.display,
    displayMedium: AppTextStyles.headline1,
    displaySmall: AppTextStyles.headline2,
    headlineLarge: AppTextStyles.headline3,
    headlineMedium: AppTextStyles.title1,
    headlineSmall: AppTextStyles.title2,
    titleLarge: AppTextStyles.title3,
    titleMedium: AppTextStyles.label,
    titleSmall: AppTextStyles.labelSmall,
    bodyLarge: AppTextStyles.bodyLarge,
    bodyMedium: AppTextStyles.body,
    bodySmall: AppTextStyles.bodySmall,
    labelLarge: AppTextStyles.button,
    labelMedium: AppTextStyles.caption,
    labelSmall: AppTextStyles.tiny,
  );

  static ThemeData get dark => ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    fontFamily: AppTextStyles.fontFamilyBody,
    scaffoldBackgroundColor: AppColors.background,
    colorScheme: _colorScheme,
    textTheme: _textTheme,
  );
}
