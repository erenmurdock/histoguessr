import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_page_theme.dart';
import '../../core/theme/app_room_theme.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/app_confirm_dialog.dart';
import '../../core/widgets/film_header.dart';
import '../../l10n/app_localizations.dart';
import 'room_identity_dialog.dart';
import 'room_options.dart';
import 'room_setup.dart';
import 'room_state.dart';

/// The owner changes the room's settings (lobby, A13.5). [onSave] returns
/// why it did not work, or null: then the window closes.
class RoomSettingsDialog extends ConsumerStatefulWidget {
  const RoomSettingsDialog({
    super.key,
    required this.settings,
    required this.onSave,
  });

  final RoomSettings settings;
  final Future<String?> Function(RoomSettings settings) onSave;

  @override
  ConsumerState<RoomSettingsDialog> createState() => _RoomSettingsDialogState();
}

class _RoomSettingsDialogState extends ConsumerState<RoomSettingsDialog> {
  late RoomSetup _setup = RoomSetup.of(widget.settings);
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    if (_saving) return;
    final next = _setup.toSettings();
    if (_setup == RoomSetup.of(widget.settings)) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await widget.onSave(next);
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
    final few = watchFewPhotos(ref, _setup);
    final problem = few ? l.roomFewPhotos : _error;
    return PageDialog(
      title: l.roomSettingsTitle,
      maxWidth: AppRoomSizes.optionsDialog,
      sheet: phone,
      children: [
        RoomOptions(
          setup: _setup,
          keep: RoomSetup.of(widget.settings).play,
          width:
              math.min(
                MediaQuery.sizeOf(context).width - 2 * AppSpacing.s18,
                AppRoomSizes.optionsDialog,
              ) -
              2 * AppSpacing.s20,
          onChanged: (next) {
            if (!_saving) setState(() => _setup = next);
          },
        ),
        const SizedBox(height: AppSpacing.s18),
        if (problem != null) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              problem,
              style: AppPageText.body(
                16,
                weight: FontWeight.w600,
                color: AppColors.danger,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.s12),
        ],
        DialogActions(
          saving: _saving,
          onSave: few ? null : _save,
          onCancel: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
