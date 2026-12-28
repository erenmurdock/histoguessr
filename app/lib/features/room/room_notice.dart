import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_page_theme.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/app_button.dart';
import '../../l10n/app_localizations.dart';
import '../login/login_film_shell.dart';

/// One button of a [RoomNotice]; null [onPressed] = not yet.
typedef NoticeAction = ({String label, VoidCallback? onPressed});

/// Everything about a room that is not the room itself (not found, full,
/// removed …): the film on the left, heading, one text and what to do next.
/// The focus starts on the heading, so it is read out.
class RoomNotice extends StatefulWidget {
  const RoomNotice({
    super.key,
    required this.title,
    required this.body,
    this.actions = const [],
    this.extra,
    this.extraNote,
  });

  final String title;
  final String body;

  /// The first one is the yellow button (unless [extra] has it).
  final List<NoticeAction> actions;

  /// Between text and buttons (the code form).
  final Widget? extra;

  /// Small line under the text (connection lost).
  final String? extraNote;

  @override
  State<RoomNotice> createState() => _RoomNoticeState();
}

class _RoomNoticeState extends State<RoomNotice> {
  final FocusNode _heading = FocusNode(
    debugLabel: 'room-notice',
    skipTraversal: true,
  );

  @override
  void initState() {
    super.initState();
    _focusHeading();
  }

  @override
  void didUpdateWidget(RoomNotice old) {
    super.didUpdateWidget(old);
    if (old.title != widget.title) _focusHeading();
  }

  void _focusHeading() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _heading.requestFocus();
  });

  @override
  void dispose() {
    _heading.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final extra = widget.extra;
    return LoginFilmShell(
      filmTitle: l.roomNav,
      filmText: l.roomCreateSubtitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Focus(focusNode: _heading, child: LoginHeading(widget.title)),
          const SizedBox(height: AppSpacing.s10),
          Semantics(
            liveRegion: true,
            child: Text(
              widget.body,
              style: AppPageText.body(19, color: AppColors.textSecondary),
            ),
          ),
          if (widget.extraNote case final n?) ...[
            const SizedBox(height: AppSpacing.s10),
            Text(
              n,
              style: AppPageText.body(
                16,
                weight: FontWeight.w600,
                color: AppColors.danger,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.s22),
          if (extra != null) ...[extra, const SizedBox(height: AppSpacing.s12)],
          for (final (i, action) in widget.actions.indexed) ...[
            if (i > 0) const SizedBox(height: AppSpacing.s12),
            AppButton(
              key: ValueKey('notice-action-$i'),
              label: action.label,
              variant: i == 0 && extra == null
                  ? AppButtonVariant.primary
                  : AppButtonVariant.outlined,
              size: AppButtonSize.page,
              height: AppPageSizes.loginButton,
              fontSize: 24,
              fullWidth: true,
              onPressed: action.onPressed,
            ),
          ],
        ],
      ),
    );
  }
}
