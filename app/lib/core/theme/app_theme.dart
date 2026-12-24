import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_radius.dart';
import 'app_sizes.dart';
import 'app_text_styles.dart';

/// PastPin light theme (A12.1).
abstract final class AppTheme {
  static const ColorScheme _colorScheme = ColorScheme(
    brightness: Brightness.light,
    primary: AppColors.accent,
    onPrimary: AppColors.onAccent,
    secondary: AppColors.accentText,
    onSecondary: AppColors.onDock,
    error: AppColors.danger,
    onError: AppColors.onDock,
    surface: AppColors.surface,
    onSurface: AppColors.textPrimary,
    onSurfaceVariant: AppColors.textSecondary,
    surfaceContainerHighest: AppColors.surfaceRaised,
    surfaceContainerHigh: AppColors.surfaceRaised,
    surfaceContainer: AppColors.surface,
    surfaceContainerLow: AppColors.surface,
    surfaceContainerLowest: AppColors.surface,
    surfaceTint: Colors.transparent,
    outline: AppColors.border,
    outlineVariant: AppColors.borderStrong,
    inverseSurface: AppColors.dock,
    onInverseSurface: AppColors.onDock,
    inversePrimary: AppColors.accent,
    shadow: Colors.transparent,
    scrim: AppColors.scrim,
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

  static final RoundedRectangleBorder _cardShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(AppRadius.card),
    side: const BorderSide(
      width: AppSizes.borderWidth,
      color: AppColors.border,
    ),
  );

  static ThemeData get light => ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    fontFamily: AppTextStyles.fontFamilyBody,
    fontFamilyFallback: AppTextStyles.fontFamilyFallback,
    scaffoldBackgroundColor: AppColors.background,
    colorScheme: _colorScheme,
    textTheme: _textTheme,
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: AppColors.accentText,
      selectionColor: AppColors.accent.withValues(alpha: 0.5),
      selectionHandleColor: AppColors.accentText,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.dock,
      contentTextStyle: AppTextStyles.body.copyWith(color: AppColors.onDock),
      actionTextColor: AppColors.accent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: _cardShape,
      textStyle: AppTextStyles.body,
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: const WidgetStatePropertyAll(AppColors.surface),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(0),
        shape: WidgetStatePropertyAll(_cardShape),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: _cardShape,
      barrierColor: AppColors.scrim.withValues(alpha: 0.6),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: AppColors.dock,
        borderRadius: BorderRadius.circular(AppRadius.small),
      ),
      textStyle: AppTextStyles.bodySmall.copyWith(color: AppColors.onDock),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: AppColors.accentText,
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(
        AppColors.borderStrong.withValues(alpha: 0.7),
      ),
      radius: const Radius.circular(AppRadius.pill),
    ),
  );
}
