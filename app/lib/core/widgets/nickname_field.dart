import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'app_text_field.dart';

/// What the live availability line under the nickname field says.
enum NicknameStatusKind {
  /// Nothing to say (empty, unchanged own name).
  idle,

  /// The server is being asked.
  checking,

  /// The server said the name is free.
  available,

  /// A local rule or the server refused the name ([NicknameStatus.message]).
  error,
}

class NicknameStatus {
  const NicknameStatus(this.kind, [this.message]);

  static const idle = NicknameStatus(NicknameStatusKind.idle);

  final NicknameStatusKind kind;
  final String? message;
}

/// The nickname input with the rules line and a live availability line
/// (A11.0a). Presentation only: the screen does the debounce and the checks.
/// The availability line is a polite live region.
class NicknameField extends StatelessWidget {
  const NicknameField({
    super.key,
    required this.controller,
    required this.label,
    required this.rules,
    required this.status,
    required this.checkingText,
    required this.availableText,
    this.hintText,
    this.enabled = true,
    this.onChanged,
    this.onSubmitted,
    this.focusNode,
  });

  final TextEditingController controller;
  final String label;
  final String? hintText;

  /// "3-20 characters; …" (always shown).
  final String rules;
  final NicknameStatus status;
  final String checkingText;
  final String availableText;
  final bool enabled;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final isError = status.kind == NicknameStatusKind.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        AppTextField(
          label: label,
          controller: controller,
          hintText: hintText,
          enabled: enabled,
          focusNode: focusNode,
          textInputAction: TextInputAction.done,
          errorText: isError ? status.message : null,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
        ),
        const SizedBox(height: AppSpacing.s6),
        if (!isError)
          Semantics(
            liveRegion: true,
            container: true,
            child: _StatusLine(
              status: status,
              checkingText: checkingText,
              availableText: availableText,
            ),
          ),
        Text(
          rules,
          style: AppTextStyles.bodySmall.copyWith(color: AppColors.textMuted),
        ),
      ],
    );
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({
    required this.status,
    required this.checkingText,
    required this.availableText,
  });

  final NicknameStatus status;
  final String checkingText;
  final String availableText;

  @override
  Widget build(BuildContext context) {
    final (icon, text, color) = switch (status.kind) {
      NicknameStatusKind.checking => (
        LucideIcons.loaderCircle,
        checkingText,
        AppColors.textSecondary,
      ),
      NicknameStatusKind.available => (
        LucideIcons.check,
        availableText,
        AppColors.success,
      ),
      _ => (null, null, AppColors.textSecondary),
    };
    if (text == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s4),
      child: Row(
        key: ValueKey('nickname-status-${status.kind.name}'),
        children: [
          Icon(icon, size: AppSizes.avatarCheckIcon + 1, color: color),
          const SizedBox(width: AppSpacing.s6),
          Flexible(
            child: Text(
              text,
              style: AppTextStyles.bodySmall.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}
