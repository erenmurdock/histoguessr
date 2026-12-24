import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/game_error.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_sizes.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_text_field.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/game_error_l10n.dart';
import 'confirm_word.dart';
import 'profile_controller.dart';

/// What the delete dialog resolved to.
enum DeleteDialogResult { deleted, reauth, cancelled }

/// Confirmation dialog of "Delete my account" (A7.3). States what is deleted,
/// asks for the confirmation word of the user's language and only then
/// enables the button. The server always gets the constant `DELETE`.
class DeleteAccountDialog extends ConsumerStatefulWidget {
  const DeleteAccountDialog({super.key});

  @override
  ConsumerState<DeleteAccountDialog> createState() =>
      _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends ConsumerState<DeleteAccountDialog> {
  final TextEditingController _word = TextEditingController();

  @override
  void dispose() {
    _word.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    final done = await ref
        .read(profileControllerProvider.notifier)
        .deleteAccount();
    if (done && mounted) Navigator.of(context).pop(DeleteDialogResult.deleted);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final s = ref.watch(profileControllerProvider);
    final error = s.deleteError;
    final reauth = error is ReauthRequired;
    final matches = confirmWordMatches(_word.text, l.profileDeleteWord);
    final busy = s.deleting;

    return Dialog(
      backgroundColor: AppColors.surface,
      insetPadding: const EdgeInsets.all(AppSpacing.s16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: const BorderSide(
          width: AppSizes.borderWidth,
          color: AppColors.borderStrong,
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSizes.loginCardMaxWidth),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.s24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  l.profileDeleteTitle,
                  style: AppTextStyles.title1.copyWith(fontSize: 28),
                ),
              ),
              const SizedBox(height: AppSpacing.s12),
              Text(
                l.profileDeleteBody,
                style: AppTextStyles.body.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.s8),
              for (final item in [
                l.profileDeleteItemProfile,
                l.profileDeleteItemGames,
                l.profileDeleteItemSessions,
              ])
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.s4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '•  ',
                        style: AppTextStyles.body.copyWith(
                          color: AppColors.danger,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          item,
                          style: AppTextStyles.body.copyWith(
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: AppSpacing.s16),
              Text(
                l.profileDeletePrompt(l.profileDeleteWord),
                style: AppTextStyles.body.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.s10),
              AppTextField(
                label: l.profileDeleteField,
                controller: _word,
                enabled: !busy,
                autofillHints: const [],
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) {
                  if (matches && !busy) _delete();
                },
              ),
              if (error != null) ...[
                const SizedBox(height: AppSpacing.s12),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    reauth ? l.profileReauthPrompt : l.messageFor(error),
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.danger,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.s20),
              if (reauth)
                AppButton(
                  label: l.profileReauthPrompt,
                  size: AppButtonSize.large,
                  fullWidth: true,
                  onPressed: () =>
                      Navigator.of(context).pop(DeleteDialogResult.reauth),
                )
              else
                AppButton(
                  label: busy ? l.profileDeleting : l.profileDeleteConfirm,
                  variant: AppButtonVariant.dangerText,
                  size: AppButtonSize.large,
                  fullWidth: true,
                  onPressed: matches && !busy ? _delete : null,
                ),
              const SizedBox(height: AppSpacing.s8),
              AppButton(
                label: l.profileDeleteCancel,
                variant: AppButtonVariant.text,
                fullWidth: true,
                onPressed: busy
                    ? null
                    : () =>
                          Navigator.of(context)
                              .pop(DeleteDialogResult.cancelled),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
