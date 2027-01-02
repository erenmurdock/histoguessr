import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import 'interactive_surface.dart';

/// A 44 px wide table checkbox cell (A8.4 bulk table, A8.5 image table).
/// [onTap] null = nothing to select here: an empty cell of the same width, so
/// the columns stay aligned. Toggle semantics, keyboard focus ring through
/// [InteractiveSurface].
class AdminCheckCell extends StatelessWidget {
  const AdminCheckCell({
    super.key,
    required this.value,
    required this.onTap,
    required this.label,
    this.enabled = true,
  });

  static const double width = AppSizes.minTouchTarget;

  final bool value;
  final VoidCallback? onTap;

  /// Screen reader label (e.g. "Select all", "Select image X").
  final String label;

  /// false = shown but locked (a run is working on the selection).
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    // Nothing to select: no control, no semantics (a screen reader should not
    // announce a checkbox that does not exist).
    if (onTap == null) return const SizedBox(width: width);
    final box = SizedBox(
      width: width,
      child: InteractiveSurface(
        semanticLabel: label,
        toggled: value,
        radius: AppRadius.small,
        onTap: enabled ? onTap : null,
        builder: (context, hovered) => SizedBox(
          width: width,
          height: AppSizes.minTouchTarget,
          child: Center(
            child: Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: value ? AppColors.accent : AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.small),
                border: Border.all(
                  color: value || hovered
                      ? AppColors.accentText
                      : AppColors.borderStrong,
                ),
              ),
              child: value
                  ? const Icon(
                      LucideIcons.check,
                      size: 14,
                      color: AppColors.onAccent,
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
    if (enabled) return box;
    // A locked box keeps its tap: the row behind it must not open.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: () {},
      child: box,
    );
  }
}
