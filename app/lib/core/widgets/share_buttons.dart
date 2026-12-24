import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'interactive_surface.dart';

/// One share action: label, icon and what it does (null = disabled).
class ShareAction {
  const ShareAction({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
}

/// Two-column grid of share buttons (A5.5): height 48, radius 10, strong
/// border, surface fill, 14/600 label with an icon.
class ShareButtons extends StatelessWidget {
  const ShareButtons({super.key, required this.actions});

  static const double height = 48;

  final List<ShareAction> actions;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < actions.length; i += 2) {
      if (rows.isNotEmpty) rows.add(const SizedBox(height: AppSpacing.s10));
      rows.add(
        Row(
          children: [
            Expanded(child: _ShareButton(action: actions[i])),
            const SizedBox(width: AppSpacing.s10),
            Expanded(
              child: i + 1 < actions.length
                  ? _ShareButton(action: actions[i + 1])
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      );
    }
    return Column(mainAxisSize: MainAxisSize.min, children: rows);
  }
}

class _ShareButton extends StatelessWidget {
  const _ShareButton({required this.action});

  final ShareAction action;

  @override
  Widget build(BuildContext context) {
    return InteractiveSurface(
      semanticLabel: action.label,
      onTap: action.onPressed,
      radius: AppRadius.button,
      builder: (context, hovered) => Container(
        height: ShareButtons.height,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12),
        decoration: BoxDecoration(
          color: hovered ? AppColors.surfaceRaised : AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.button),
          border: Border.all(
            width: AppSizes.borderWidth,
            color: AppColors.borderStrong,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              action.icon,
              size: AppSizes.icon16,
              color: AppColors.accentText,
            ),
            const SizedBox(width: AppSpacing.s8),
            Flexible(
              child: Text(
                action.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.label,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
