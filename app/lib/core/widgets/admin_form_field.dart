import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'interactive_surface.dart';

/// A labelled form row of the admin image page (A8.3c): visible label (13/600)
/// above the [child], a [help] line (12, muted) and an [error] below it. The
/// error is announced (live region).
class AdminFormField extends StatelessWidget {
  const AdminFormField({
    super.key,
    required this.label,
    required this.child,
    this.help,
    this.error,
  });

  final String label;
  final Widget child;
  final String? help;
  final String? error;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: AppTextStyles.adminFieldLabel),
        const SizedBox(height: AppSpacing.s6),
        child,
        if (help != null) ...[
          const SizedBox(height: AppSpacing.s6),
          Text(
            help!,
            style: AppTextStyles.caption.copyWith(
              color: AppColors.textMuted,
              height: 1.5,
            ),
          ),
        ],
        if (error != null) ...[
          const SizedBox(height: AppSpacing.s6),
          Semantics(
            liveRegion: true,
            child: Text(
              error!,
              style: AppTextStyles.caption.copyWith(color: AppColors.danger),
            ),
          ),
        ],
      ],
    );
  }
}

/// Two equal columns with a 12 px gap; one column when narrower than
/// [singleColumnBelow]. A child wrapped in [AdminFieldSpan] takes the row.
class AdminFieldGrid extends StatelessWidget {
  const AdminFieldGrid({
    super.key,
    required this.children,
    this.singleColumnBelow = 420,
  });

  final List<Widget> children;
  final double singleColumnBelow;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = AppSpacing.s12;
        final two = constraints.maxWidth >= singleColumnBelow;
        final half = (constraints.maxWidth - gap) / 2;
        return Wrap(
          spacing: gap,
          runSpacing: AppSpacing.s14,
          children: [
            for (final c in children)
              SizedBox(
                width: !two || c is AdminFieldSpan
                    ? constraints.maxWidth
                    : half,
                child: c,
              ),
          ],
        );
      },
    );
  }
}

/// Marks a grid child that spans both columns.
class AdminFieldSpan extends StatelessWidget {
  const AdminFieldSpan({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// Text input of the admin form (A8.3c): 44 px high, radius 10, strong border,
/// background fill, accent border while focused. [semanticLabel] is the
/// accessible name (the visible label sits in [AdminFormField]).
class AdminTextInput extends StatelessWidget {
  const AdminTextInput({
    super.key,
    required this.controller,
    required this.semanticLabel,
    this.onChanged,
    this.onSubmitted,
    this.enabled = true,
    this.hasError = false,
    this.keyboardType,
    this.inputFormatters,
    this.textInputAction = TextInputAction.next,
    this.maxLength,
    this.textCapitalization = TextCapitalization.none,
    this.bold = false,
  });

  final TextEditingController controller;
  final String semanticLabel;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool enabled;
  final bool hasError;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final TextInputAction textInputAction;
  final int? maxLength;
  final TextCapitalization textCapitalization;

  /// Year inputs use 15/600 instead of 14/500.
  final bool bold;

  OutlineInputBorder _border(Color color, {double width = 1}) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.input),
        borderSide: BorderSide(color: color, width: width),
      );

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticLabel,
      textField: true,
      child: SizedBox(
        height: AppSizes.adminFieldHeight,
        child: TextField(
          controller: controller,
          enabled: enabled,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          keyboardType: keyboardType,
          inputFormatters: inputFormatters,
          textInputAction: textInputAction,
          textCapitalization: textCapitalization,
          maxLength: maxLength,
          scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 120),
          cursorColor: AppColors.accentText,
          style: AppTextStyles.body.copyWith(
            color: enabled ? AppColors.textPrimary : AppColors.textMuted,
            fontSize: bold ? 16 : 15,
            fontWeight: bold ? FontWeight.w600 : FontWeight.w500,
          ),
          decoration: InputDecoration(
            counterText: '',
            filled: true,
            // A closed (locked or busy) input looks the same everywhere:
            // muted text, surface fill, soft border.
            fillColor: enabled ? AppColors.surface : AppColors.surfaceRaised,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.s12,
            ),
            enabledBorder: _border(
              hasError ? AppColors.danger : AppColors.borderStrong,
            ),
            disabledBorder: _border(AppColors.border),
            focusedBorder: _border(
              hasError ? AppColors.danger : AppColors.accentText,
              width: AppSizes.focusRingWidth,
            ),
          ),
        ),
      ),
    );
  }
}

/// One choice of an [AdminSelect].
class AdminSelectOption<T> {
  const AdminSelectOption({required this.value, required this.label});

  final T value;
  final String label;
}

/// Select (drop-down) of the admin form (A8.3c): the look of
/// [AdminTextInput], keyboard operable, announced with [semanticLabel].
class AdminSelect<T> extends StatelessWidget {
  const AdminSelect({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    required this.semanticLabel,
    this.hint,
    this.hasError = false,
  });

  final List<AdminSelectOption<T>> options;
  final T? value;

  /// null = disabled.
  final ValueChanged<T?>? onChanged;
  final String semanticLabel;
  final String? hint;
  final bool hasError;

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    final hasValue = options.any((o) => o.value == value);
    return Semantics(
      label: semanticLabel,
      container: true,
      child: Container(
        height: AppSizes.adminFieldHeight,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s10),
        decoration: BoxDecoration(
          color: enabled ? AppColors.surface : AppColors.surfaceRaised,
          borderRadius: BorderRadius.circular(AppRadius.input),
        ),
        // Drawn on top so the border takes no room: the button inside gets the
        // full 44 px.
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.input),
          border: Border.all(
            width: AppSizes.borderWidth,
            color: hasError
                ? AppColors.danger
                : (enabled ? AppColors.borderStrong : AppColors.border),
          ),
        ),
        // The drop-down button is at least 48 px high; it is centred in the
        // 44 px field (the 2 px at each end are only padding).
        child: OverflowBox(
          maxHeight: kMinInteractiveDimension,
          child: DropdownButtonHideUnderline(
            child: DropdownButton<T>(
              isExpanded: true,
              value: hasValue ? value : null,
              itemHeight: null,
              dropdownColor: AppColors.surfaceRaised,
              borderRadius: BorderRadius.circular(AppRadius.input),
              // Lucide only (CLAUDE.md): not Material's arrow_drop_down.
              icon: const Icon(LucideIcons.chevronDown),
              iconSize: AppSizes.icon18,
              iconEnabledColor: AppColors.textSecondary,
              iconDisabledColor: AppColors.textMuted,
              focusColor: AppColors.surfaceRaised,
              style: AppTextStyles.body.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w500,
              ),
              hint: hint == null
                  ? null
                  : Text(
                      hint!,
                      style: AppTextStyles.body.copyWith(
                        color: AppColors.textMuted,
                      ),
                    ),
              onChanged: onChanged,
              items: [
                for (final o in options)
                  DropdownMenuItem<T>(
                    value: o.value,
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(o.label, overflow: TextOverflow.ellipsis),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Multi-line text input of the admin form (A8.3c-2b): padding 10×12, radius
/// 10, 14/500 with a 1.5 line height; grows downwards up to [maxLines].
class AdminTextArea extends StatelessWidget {
  const AdminTextArea({
    super.key,
    required this.controller,
    required this.semanticLabel,
    this.onChanged,
    this.enabled = true,
    this.hasError = false,
    this.minLines = 3,
    this.maxLines = 8,
    this.maxLength,
  });

  final TextEditingController controller;
  final String semanticLabel;
  final ValueChanged<String>? onChanged;
  final bool enabled;
  final bool hasError;
  final int minLines;
  final int maxLines;
  final int? maxLength;

  OutlineInputBorder _border(Color color, {double width = 1}) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.input),
        borderSide: BorderSide(color: color, width: width),
      );

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticLabel,
      textField: true,
      multiline: true,
      child: TextField(
        controller: controller,
        enabled: enabled,
        onChanged: onChanged,
        minLines: minLines,
        maxLines: maxLines,
        maxLength: maxLength,
        keyboardType: TextInputType.multiline,
        textInputAction: TextInputAction.newline,
        scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 120),
        cursorColor: AppColors.accentText,
        style: AppTextStyles.body.copyWith(
          color: enabled ? AppColors.textPrimary : AppColors.textMuted,
          fontSize: 15,
          fontWeight: FontWeight.w500,
          height: 1.5,
        ),
        decoration: InputDecoration(
          counterText: '',
          filled: true,
          fillColor: enabled ? AppColors.surface : AppColors.surfaceRaised,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s12,
            vertical: AppSpacing.s10,
          ),
          enabledBorder: _border(
            hasError ? AppColors.danger : AppColors.borderStrong,
          ),
          disabledBorder: _border(AppColors.border),
          focusedBorder: _border(
            hasError ? AppColors.danger : AppColors.accentText,
            width: AppSizes.focusRingWidth,
          ),
        ),
      ),
    );
  }
}

/// A check box of the admin form (A8.3c-2b): a 20×20 box with the accent
/// fill when ticked, in a row of at least 44 px; announced as a toggle.
class AdminCheckbox extends StatelessWidget {
  const AdminCheckbox({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;

  /// Null = read only.
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return InteractiveSurface(
      semanticLabel: label,
      toggled: value,
      radius: AppRadius.small,
      onTap: onChanged == null ? null : () => onChanged!(!value),
      builder: (context, hovered) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.minTouchTarget),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: value ? AppColors.accent : AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.small),
                border: Border.all(
                  color: value || hovered
                      ? AppColors.accentText
                      : AppColors.borderStrong,
                ),
              ),
              child: value
                  ? const Icon(
                      LucideIcons.check,
                      size: 14,
                      color: AppColors.onAccent,
                    )
                  : null,
            ),
            const SizedBox(width: AppSpacing.s10),
            Flexible(
              child: Text(
                label,
                style: AppTextStyles.body.copyWith(
                  color: AppColors.textPrimary,
                  fontSize: 15,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
