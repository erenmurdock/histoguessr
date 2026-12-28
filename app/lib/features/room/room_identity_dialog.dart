import 'package:flutter/material.dart';

import '../../core/profile/avatars.dart';
import '../../core/profile/nickname.dart';
import '../../core/theme/app_page_theme.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_confirm_dialog.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/avatar_picker.dart';
import '../../core/widgets/film_header.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/room_l10n.dart';

/// Name and avatar for rooms (guests, A13.5), on the entry page and in the
/// lobby. [onSave] returns why it did not work (shown under the name, the
/// window stays), or null: then the window closes with `true`.
class RoomIdentityDialog extends StatefulWidget {
  const RoomIdentityDialog({
    super.key,
    required this.name,
    required this.avatarId,
    required this.onSave,
  });

  final String name;
  final int avatarId;
  final Future<String?> Function(String name, int avatarId) onSave;

  @override
  State<RoomIdentityDialog> createState() => _RoomIdentityDialogState();
}

class _RoomIdentityDialogState extends State<RoomIdentityDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.name,
  );
  final FocusNode _focus = FocusNode();
  late int _avatar = widget.avatarId;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final l = AppLocalizations.of(context);
    final problem = nicknameProblem(_name.text);
    if (problem != null) {
      setState(() => _error = l.roomNameProblem(problem));
      _focus.requestFocus();
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await widget.onSave(cleanNickname(_name.text), _avatar);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _saving = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final phone = isPhonePage(context);
    return PageDialog(
      title: l.roomIdentityTitle,
      maxWidth: AppPageSizes.profileDialog,
      sheet: phone,
      children: [
        AppTextField(
          key: const ValueKey('dialog-name'),
          label: l.roomIdentityName,
          controller: _name,
          focusNode: _focus,
          errorText: _error,
          large: true,
          enabled: !_saving,
          textInputAction: TextInputAction.done,
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
          onSubmitted: (_) => _save(),
        ),
        const SizedBox(height: AppSpacing.s18),
        AvatarPicker(
          selected: _avatar,
          columns: phone
              ? AppPageSizes.profileAvatarColumnsPhone
              : AppPageSizes.profileAvatarColumns,
          groupLabel: l.identityAvatarLabel,
          itemLabel: (id) => l.identityAvatarItem(id, avatarCount),
          onChanged: _saving ? null : (id) => setState(() => _avatar = id),
        ),
        const SizedBox(height: AppSpacing.s20),
        DialogActions(
          saving: _saving,
          onSave: _save,
          onCancel: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

/// "Save" and "Cancel" under a room window.
class DialogActions extends StatelessWidget {
  const DialogActions({
    super.key,
    required this.saving,
    required this.onSave,
    required this.onCancel,
  });

  final bool saving;

  /// Null = nothing that could be saved.
  final VoidCallback? onSave;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Row(
      children: [
        Expanded(
          child: AppButton(
            key: const ValueKey('dialog-save'),
            label: saving ? l.roomSaving : l.roomSave,
            size: AppButtonSize.page,
            height: AppPageSizes.buttonNavyHeight,
            fontSize: AppPageSizes.buttonNavyText,
            fullWidth: true,
            onPressed: onSave,
          ),
        ),
        const SizedBox(width: AppSpacing.s10),
        Expanded(
          child: AppButton(
            key: const ValueKey('dialog-cancel'),
            label: l.roomCancel,
            variant: AppButtonVariant.outlined,
            size: AppButtonSize.page,
            height: AppPageSizes.buttonNavyHeight,
            fontSize: AppPageSizes.buttonNavyText,
            fullWidth: true,
            onPressed: onCancel,
          ),
        ),
      ],
    );
  }
}
