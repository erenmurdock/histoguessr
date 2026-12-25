import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/models/identity_models.dart';
import '../../core/profile/avatars.dart';
import '../../core/profile/my_profile_providers.dart';
import '../../core/profile/nickname.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/nickname_field.dart';
import '../../core/widgets/profile_identity_editor.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/game_error_l10n.dart';
import 'identity_form.dart';

/// The nickname + avatar form (A11.0a) used by the one-time setup screen
/// and the profile settings. The caller fills [identityFormProvider] with
/// `init` first; this view only shows and edits it.
class IdentityFormView extends ConsumerStatefulWidget {
  const IdentityFormView({
    super.key,
    required this.actionLabel,
    required this.onSaved,
    this.confirmName = false,
    this.showPreview = true,
    this.avatarColumns,
    this.showChanges = true,
    this.showSavedMessage = false,
    this.actionSize = AppButtonSize.medium,
    this.actionFullWidth = false,
    this.actionKey,
  });

  final String actionLabel;

  /// After a successful save (the server's answer; null when nothing had
  /// to be sent).
  final void Function(ProfileIdentity? saved) onSaved;

  /// Setup screen: the name is always sent (confirms the automatic one).
  final bool confirmName;
  final bool showPreview;

  /// Equal avatar rows that fill the width (the profile dialog).
  final int? avatarColumns;

  /// "You can change your nickname N more times…" line.
  final bool showChanges;
  final bool showSavedMessage;
  final AppButtonSize actionSize;
  final bool actionFullWidth;
  final Key? actionKey;

  @override
  ConsumerState<IdentityFormView> createState() => _IdentityFormViewState();
}

class _IdentityFormViewState extends ConsumerState<IdentityFormView> {
  final TextEditingController _name = TextEditingController();

  @override
  void initState() {
    super.initState();
    _name.text = ref.read(identityFormProvider).name;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  IdentityFormController get _form => ref.read(identityFormProvider.notifier);

  Future<void> _save() async {
    final ok = await _form.save(confirmName: widget.confirmName);
    if (!mounted || !ok) return;
    final userId = ref.read(authSnapshotProvider).value?.userId;
    if (userId != null) ref.invalidate(myProfileProvider(userId));
    widget.onSaved(_form.lastSaved);
  }

  String? _localMessage(AppLocalizations l, NicknameProblem p) => switch (p) {
    NicknameProblem.tooShort => l.identityNameTooShort,
    NicknameProblem.tooLong => l.identityNameTooLong,
    NicknameProblem.badCharacter => l.identityNameBadCharacter,
    NicknameProblem.noLetter => l.identityNameNoLetter,
  };

  NicknameStatus _status(AppLocalizations l, NameCheck check) =>
      switch (check) {
        NameIdle() => NicknameStatus.idle,
        NameChecking() => const NicknameStatus(NicknameStatusKind.checking),
        NameAvailable() => const NicknameStatus(NicknameStatusKind.available),
        NameLocalProblem(:final problem) => NicknameStatus(
          NicknameStatusKind.error,
          _localMessage(l, problem),
        ),
        NameServerProblem(:final error) => NicknameStatus(
          NicknameStatusKind.error,
          l.messageFor(error),
        ),
      };

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final s = ref.watch(identityFormProvider);
    // The text follows the form when the form sets it (init, after a save).
    ref.listen(identityFormProvider.select((f) => (f.initialized, f.saved)), (
      prev,
      next,
    ) {
      final name = ref.read(identityFormProvider).name;
      if (_name.text != name) _name.text = name;
    });

    final canSave =
        s.initialized &&
        !s.saving &&
        !s.nameBlocked &&
        (widget.confirmName || s.dirty);
    final changes = s.changes;
    String? changesText;
    if (widget.showChanges && changes != null) {
      final next = changes.nextChangeAt;
      changesText = changes.changesLeft == 0 && next != null
          ? l.identityNextChange(
              MaterialLocalizations.of(context)
                  .formatMediumDate(next.toLocal()),
            )
          : l.identityChangesLeft(changes.changesLeft);
    }
    final saveError = s.saveError;

    final footer = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (changesText != null)
          Text(
            changesText,
            key: const ValueKey('identity-changes'),
            style: AppTextStyles.bodySmall.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        if (saveError != null) ...[
          const SizedBox(height: AppSpacing.s8),
          Semantics(
            liveRegion: true,
            child: Text(
              l.messageFor(saveError),
              key: const ValueKey('identity-save-error'),
              style: AppTextStyles.bodySmall.copyWith(color: AppColors.danger),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.s16),
        Wrap(
          spacing: AppSpacing.s12,
          runSpacing: AppSpacing.s8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            AppButton(
              key: widget.actionKey,
              label: s.saving ? l.identitySaving : widget.actionLabel,
              size: widget.actionSize,
              fullWidth: widget.actionFullWidth,
              onPressed: canSave ? _save : null,
            ),
            if (widget.showSavedMessage && s.saved)
              Semantics(
                liveRegion: true,
                child: Text(
                  l.profileSaved,
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.success,
                  ),
                ),
              ),
          ],
        ),
      ],
    );

    return ProfileIdentityEditor(
      avatarId: s.avatar,
      onAvatarChanged: s.saving ? null : _form.avatarChosen,
      showPreview: widget.showPreview,
      avatarColumns: widget.avatarColumns,
      labels: ProfileIdentityLabels(
        avatarGroup: l.identityAvatarLabel,
        avatarItem: (id) => l.identityAvatarItem(id, avatarCount),
        preview: (id) => l.identityAvatarPreview(id),
      ),
      nameField: NicknameField(
        key: const ValueKey('nickname-field'),
        controller: _name,
        label: l.identityNicknameLabel,
        hintText: l.identityNicknameHint,
        rules: l.identityNicknameRules,
        status: _status(l, s.check),
        checkingText: l.identityChecking,
        availableText: l.identityAvailable,
        enabled: !s.saving,
        onChanged: _form.nameEdited,
        onSubmitted: (_) {
          if (canSave) _save();
        },
      ),
      footer: footer,
    );
  }
}
