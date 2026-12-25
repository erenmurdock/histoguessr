import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_page_theme.dart';
import '../theme/app_spacing.dart';
import 'app_button.dart';
import 'film_header.dart';
import 'focus_ring_ground.dart';

/// Full page on film with one message and an action (A12.4b): the game or
/// its summary could not be loaded.
class FilmNotice extends StatelessWidget {
  const FilmNotice({
    super.key,
    required this.message,
    required this.actionLabel,
    required this.onAction,
    this.current = FilmNav.none,
  });

  final FilmNav current;

  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) => FilmPage(
    current: current,
    color: AppColors.film,
    body: FocusRingGround(
      child: Center(
        child: PageFrame(
          vertical: AppSpacing.s24,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppPageSizes.notice),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  liveRegion: true,
                  child: Text(
                    message,
                    key: const ValueKey('load-error'),
                    textAlign: TextAlign.center,
                    style: AppPageText.body(20, color: AppColors.onDock),
                  ),
                ),
                const SizedBox(height: AppSpacing.s24),
                AppButton(
                  label: actionLabel,
                  size: AppButtonSize.page,
                  fullWidth: true,
                  onPressed: onAction,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
