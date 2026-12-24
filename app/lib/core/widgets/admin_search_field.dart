import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';

/// Search box of the admin lists (A8.2b): 44 px high, 10 px corners, a
/// magnifier on the left. The visible hint is only a placeholder; the
/// accessible name is [semanticLabel] ("Search images"). Typing is reported
/// as it happens; the caller debounces.
class AdminSearchField extends StatelessWidget {
  const AdminSearchField({
    super.key,
    required this.controller,
    required this.hintText,
    required this.semanticLabel,
    required this.onChanged,
    this.maxLength,
    this.focusNode,
  });

  final TextEditingController controller;
  final String hintText;
  final String semanticLabel;
  final ValueChanged<String> onChanged;

  /// Longest text the box takes (extra characters are not accepted).
  final int? maxLength;
  final FocusNode? focusNode;

  OutlineInputBorder _border(Color color, {double width = 1}) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.input),
        borderSide: BorderSide(color: color, width: width),
      );

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: AppSizes.adminSearchHeight,
      child: Semantics(
        label: semanticLabel,
        textField: true,
        child: TextField(
          controller: controller,
          focusNode: focusNode,
          onChanged: onChanged,
          textInputAction: TextInputAction.search,
          inputFormatters: [
            if (maxLength != null) LengthLimitingTextInputFormatter(maxLength),
          ],
          cursorColor: AppColors.accentText,
          style: AppTextStyles.bodySmall.copyWith(color: AppColors.textPrimary),
          decoration: InputDecoration(
            hintText: hintText,
            hintStyle: AppTextStyles.bodySmall.copyWith(
              color: AppColors.textMuted,
            ),
            filled: true,
            fillColor: AppColors.surface,
            isDense: true,
            prefixIcon: const Padding(
              padding: EdgeInsets.symmetric(horizontal: AppSpacing.s16),
              child: Icon(
                LucideIcons.search,
                size: AppSizes.adminSearchIcon,
                color: AppColors.textMuted,
              ),
            ),
            prefixIconConstraints: const BoxConstraints(),
            contentPadding: const EdgeInsets.only(
              right: AppSpacing.s16,
              top: AppSpacing.s12,
              bottom: AppSpacing.s12,
            ),
            enabledBorder: _border(AppColors.borderStrong),
            focusedBorder: _border(
              AppColors.accentText,
              width: AppSizes.focusRingWidth,
            ),
          ),
        ),
      ),
    );
  }
}
