import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'app_button.dart';

/// "Leave without saving?" dialog of the admin image form (A8.3c). Resolves
/// true when the admin chooses to leave, false (or dismissal) to stay.
Future<bool> showAdminUnsavedDialog(
  BuildContext context, {
  required String title,
  required String body,
  required String leaveLabel,
  required String stayLabel,
}) => showAdminConfirmDialog(
  context,
  title: title,
  body: body,
  confirmLabel: leaveLabel,
  cancelLabel: stayLabel,
);

/// Confirmation dialog of the admin pages (A8.3c-3). Resolves true on
/// [confirmLabel]; false on [cancelLabel] or dismissal. With no [cancelLabel]
/// it is a notice with one button (resolves false: nothing was confirmed).
/// [confirmDanger] draws the confirm button as the red text button.
Future<bool> showAdminConfirmDialog(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmLabel,
  String? cancelLabel,
  bool confirmDanger = true,
}) async {
  final leave = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: const BorderSide(
          width: AppSizes.borderWidth,
          color: AppColors.borderStrong,
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSizes.loginCardMaxWidth),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: AppTextStyles.title1.copyWith(fontSize: 26),
                ),
              ),
              const SizedBox(height: AppSpacing.s12),
              Text(
                body,
                style: AppTextStyles.body.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.s20),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: AppSpacing.s10,
                runSpacing: AppSpacing.s10,
                children: [
                  if (cancelLabel == null)
                    AppButton(
                      label: confirmLabel,
                      onPressed: () => Navigator.of(dialogContext).pop(false),
                    )
                  else ...[
                    AppButton(
                      label: confirmLabel,
                      variant: confirmDanger
                          ? AppButtonVariant.dangerText
                          : AppButtonVariant.secondary,
                      onPressed: () => Navigator.of(dialogContext).pop(true),
                    ),
                    AppButton(
                      label: cancelLabel,
                      onPressed: () => Navigator.of(dialogContext).pop(false),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
  return leave ?? false;
}
