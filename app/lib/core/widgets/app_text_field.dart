import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import '../theme/app_page_theme.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';

/// Single-line text field with a label above it (A7.1a, login e-mail).
/// Height 50, radius 12, strong border, accent border while focused; an
/// [errorText] shows below in the danger colour and is announced.
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    required this.label,
    required this.controller,
    this.hintText,
    this.errorText,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.focusNode,
    this.enabled = true,
    this.onSubmitted,
    this.onChanged,
    this.inputFormatters,
    this.scrollPadding = defaultScrollPadding,
    this.large = false,
  });

  /// Login page (A12.4b): taller, 2 px border, larger text.
  final bool large;

  final String label;
  final TextEditingController controller;
  final String? hintText;
  final String? errorText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final FocusNode? focusNode;
  final bool enabled;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;
  final List<TextInputFormatter>? inputFormatters;

  /// Room kept around the focused field when the page scrolls it into view
  /// (A9.1b): the on-screen keyboard covers the bottom of the window, so the
  /// field is lifted well above it and the button under it stays in sight.
  /// Only matters inside a scrollable on a screen with a soft keyboard.
  final EdgeInsets scrollPadding;

  static const EdgeInsets defaultScrollPadding = EdgeInsets.fromLTRB(
    20,
    20,
    20,
    120,
  );

  OutlineInputBorder _border(Color color, {double width = 1}) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.input),
        borderSide: BorderSide(color: color, width: width),
      );

  @override
  Widget build(BuildContext context) {
    final hasError = errorText != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTextStyles.label.copyWith(
            fontSize: large ? 17 : 14,
            fontWeight: large ? FontWeight.w700 : null,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: AppSpacing.s8),
        SizedBox(
          height: large ? AppPageSizes.loginField : AppSizes.textFieldHeight,
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            enabled: enabled,
            keyboardType: keyboardType,
            textInputAction: textInputAction,
            autofillHints: autofillHints,
            onSubmitted: onSubmitted,
            onChanged: onChanged,
            inputFormatters: inputFormatters,
            scrollPadding: scrollPadding,
            cursorColor: AppColors.accentText,
            style: AppTextStyles.body.copyWith(
              color: AppColors.textPrimary,
              fontSize: large ? 18 : null,
            ),
            decoration: InputDecoration(
              hintText: hintText,
              hintStyle: AppTextStyles.body.copyWith(
                color: AppColors.textMuted,
                fontSize: large ? 18 : null,
              ),
              filled: true,
              fillColor: AppColors.surface,
              contentPadding: EdgeInsets.symmetric(
                horizontal: AppSpacing.s16,
                vertical: large ? AppSpacing.s14 : 0,
              ),
              enabledBorder: _border(
                hasError ? AppColors.danger : AppColors.borderStrong,
                width: large ? AppSizes.focusRingWidth : 1,
              ),
              disabledBorder: _border(
                AppColors.border,
                width: large ? AppSizes.focusRingWidth : 1,
              ),
              focusedBorder: _border(
                hasError ? AppColors.danger : AppColors.accentText,
                width: AppSizes.focusRingWidth,
              ),
            ),
          ),
        ),
        if (hasError) ...[
          const SizedBox(height: AppSpacing.s6),
          Semantics(
            liveRegion: true,
            child: Text(
              errorText!,
              style: AppTextStyles.bodySmall.copyWith(color: AppColors.danger),
            ),
          ),
        ],
      ],
    );
  }
}
