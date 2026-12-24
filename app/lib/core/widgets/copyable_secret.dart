import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'app_button.dart';

/// A secret shown in groups of four characters with a copy button (A8.1b,
/// TOTP key). The raw value is what gets copied. The text is never logged.
class CopyableSecret extends StatelessWidget {
  const CopyableSecret({
    super.key,
    required this.label,
    required this.value,
    required this.copyLabel,
    required this.copiedMessage,
  });

  final String label;
  final String value;
  final String copyLabel;
  final String copiedMessage;

  /// "ABCD EFGH IJKL" for easier reading and typing.
  static String grouped(String value) {
    final b = StringBuffer();
    for (var i = 0; i < value.length; i++) {
      if (i > 0 && i % 4 == 0) b.write(' ');
      b.write(value[i]);
    }
    return b.toString();
  }

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!context.mounted) return;
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(copiedMessage)));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: AppTextStyles.labelSmall.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.s8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s14,
            vertical: AppSpacing.s12,
          ),
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(AppRadius.input),
            border: Border.all(
              width: AppSizes.borderWidth,
              color: AppColors.border,
            ),
          ),
          child: Semantics(
            label: label,
            value: value,
            excludeSemantics: true,
            child: Text(
              grouped(value),
              style: AppTextStyles.label.copyWith(
                letterSpacing: 1.5,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.s10),
        AppButton(
          label: copyLabel,
          variant: AppButtonVariant.secondary,
          size: AppButtonSize.small,
          leadingIcon: LucideIcons.copy,
          onPressed: () => _copy(context),
        ),
      ],
    );
  }
}
