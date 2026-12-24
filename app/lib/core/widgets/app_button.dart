import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'interactive_surface.dart';

/// [dock]: raised navy button on the dock (A12.2). [surface]: white button
/// over a photo or on the dock (A12.2).
enum AppButtonVariant {
  primary,
  secondary,
  ghost,
  tonal,
  text,
  dangerText,
  dock,
  surface,
}

/// [cta]: the admin panel's page action (A8.1b): 48 px, radius 12, 15/700.
/// [hero]: the guess screen's main action on the dock (A12.2): 72 px, 32.
/// [heroPhone]: the same on the phone: 62 px, 32.
/// [heroAside]: the hint button next to it: 72 px, 18/700 Barlow.
/// [step]: dock year steps (A12.2): 44 px, 17/700 Barlow.
/// [stepPhone]: phone year steps: 48 px, 18/700 Barlow.
enum AppButtonSize {
  small,
  medium,
  large,
  xlarge,
  cta,
  hero,
  heroPhone,
  heroAside,
  step,
  stepPhone,
}

class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.size = AppButtonSize.medium,
    this.leadingIcon,
    this.trailingIcon,
    this.fullWidth = false,
    this.semanticLabel,
    this.suffixLabel,
    this.leadingIconColor,
    this.focusNode,
    this.dense = false,
    this.height,
  });

  /// Overrides the size's height (the desktop guess panel's action row
  /// follows the window height, A12.2).
  final double? height;

  final String label;

  /// null = disabled.
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final AppButtonSize size;
  final IconData? leadingIcon;
  final IconData? trailingIcon;
  final bool fullWidth;
  final String? semanticLabel;

  /// Muted text after the label (e.g. a cost such as "-500").
  final String? suffixLabel;

  /// Overrides the leading icon colour (default: the label colour).
  final Color? leadingIconColor;

  /// Lets a parent move the focus to this button (e.g. "Next round").
  final FocusNode? focusNode;

  /// 40 px high instead of the size's height (short desktop windows, A5.4).
  final bool dense;

  double get _height => height != null
      ? height!
      : dense
      ? AppSizes.buttonHeight40
      : switch (size) {
          AppButtonSize.small || AppButtonSize.step => AppSizes.buttonHeight44,
          AppButtonSize.medium ||
          AppButtonSize.cta ||
          AppButtonSize.stepPhone => AppSizes.buttonHeight48,
          AppButtonSize.hero ||
          AppButtonSize.heroAside => AppSizes.dockActionHeight,
          AppButtonSize.heroPhone => AppSizes.phoneActionHeight,
          AppButtonSize.large => AppSizes.buttonHeight52,
          AppButtonSize.xlarge => AppSizes.buttonHeight56,
        };

  double get _radius => switch (size) {
    AppButtonSize.step || AppButtonSize.stepPhone => AppRadius.small,
    _ => AppRadius.button,
  };

  double get _horizontalPadding => switch (size) {
    AppButtonSize.small => AppSpacing.s16,
    AppButtonSize.medium || AppButtonSize.cta => AppSpacing.s20,
    AppButtonSize.large => AppSpacing.s24,
    AppButtonSize.xlarge => 26,
    AppButtonSize.hero || AppButtonSize.heroPhone => AppSpacing.s12,
    AppButtonSize.heroAside => AppSpacing.s12,
    AppButtonSize.step || AppButtonSize.stepPhone => AppSpacing.s8,
  };

  TextStyle get _textStyle => switch (size) {
    AppButtonSize.small => AppTextStyles.button.copyWith(fontSize: 17),
    AppButtonSize.medium => AppTextStyles.button.copyWith(fontSize: 19),
    AppButtonSize.large => AppTextStyles.button,
    AppButtonSize.xlarge => AppTextStyles.button.copyWith(fontSize: 22),
    AppButtonSize.cta => AppTextStyles.button.copyWith(fontSize: 19),
    AppButtonSize.hero || AppButtonSize.heroPhone => AppTextStyles.heroButton,
    AppButtonSize.heroAside => AppTextStyles.dockHint,
    AppButtonSize.step => AppTextStyles.dockStep,
    AppButtonSize.stepPhone => AppTextStyles.dockStep.copyWith(fontSize: 18),
  };

  double get _iconSize => switch (size) {
    AppButtonSize.hero ||
    AppButtonSize.heroPhone ||
    AppButtonSize.heroAside => AppSizes.dockIcon,
    _ => AppSizes.icon18,
  };

  /// The guess-screen action buttons (A12.2: yellow "Tahmin et", white hint
  /// button): disabled they are navy raised with light-blue text instead of
  /// a faded fill (on the navy / film ground a 40 % fill looked muddy).
  bool get _ownDisabledLook =>
      (variant == AppButtonVariant.primary ||
          variant == AppButtonVariant.surface) &&
      (size == AppButtonSize.hero ||
          size == AppButtonSize.heroPhone ||
          size == AppButtonSize.heroAside);

  @override
  Widget build(BuildContext context) {
    return InteractiveSurface(
      semanticLabel: semanticLabel ?? label,
      focusNode: focusNode,
      onTap: onPressed,
      radius: _radius,
      dimWhenDisabled: !_ownDisabledLook,
      builder: (context, hovered) {
        final (bg, fg, border) = _ownDisabledLook && onPressed == null
            ? (AppColors.dockRaised, AppColors.roundDone, null)
            : _colors(hovered);
        final iconColor = fg;
        return Container(
          height: _height,
          width: fullWidth ? double.infinity : null,
          padding: EdgeInsets.symmetric(horizontal: _horizontalPadding),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(_radius),
            border: border == null
                ? null
                : Border.all(width: AppSizes.borderWidth, color: border),
          ),
          child: Row(
            mainAxisSize: fullWidth ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (leadingIcon != null) ...[
                Icon(
                  leadingIcon,
                  size: _iconSize,
                  color: leadingIconColor ?? iconColor,
                ),
                // An empty label = an icon-only button (its name is the
                // semantic label).
                if (label.isNotEmpty) const SizedBox(width: AppSpacing.s8),
              ],
              if (label.isNotEmpty)
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _textStyle.copyWith(color: fg),
                  ),
                ),
              if (suffixLabel != null) ...[
                const SizedBox(width: AppSpacing.s8),
                Text(
                  suffixLabel!,
                  maxLines: 1,
                  style: AppTextStyles.label.copyWith(
                    color: AppColors.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
              if (trailingIcon != null) ...[
                const SizedBox(width: AppSpacing.s8),
                Icon(trailingIcon, size: AppSizes.icon18, color: iconColor),
              ],
            ],
          ),
        );
      },
    );
  }

  /// (background, foreground, border)
  (Color?, Color, Color?) _colors(bool hovered) {
    return switch (variant) {
      AppButtonVariant.primary => (
        hovered ? AppColors.accentLight : AppColors.accent,
        AppColors.onAccent,
        null,
      ),
      AppButtonVariant.secondary => (
        hovered ? AppColors.surfaceRaised : null,
        AppColors.textPrimary,
        AppColors.borderStrong,
      ),
      AppButtonVariant.ghost => (
        null,
        AppColors.textPrimary,
        hovered ? AppColors.borderStrong : AppColors.border,
      ),
      AppButtonVariant.tonal => (
        AppColors.surfaceRaised,
        AppColors.textPrimary,
        hovered ? AppColors.borderStrong : AppColors.border,
      ),
      AppButtonVariant.text => (
        null,
        hovered ? AppColors.textPrimary : AppColors.accentText,
        null,
      ),
      AppButtonVariant.dangerText => (null, AppColors.danger, null),
      AppButtonVariant.dock => (
        AppColors.dockRaised,
        AppColors.onDock,
        hovered ? AppColors.onDockMuted : null,
      ),
      AppButtonVariant.surface => (
        hovered ? AppColors.surfaceRaised : AppColors.surface,
        AppColors.textPrimary,
        null,
      ),
    };
  }
}
