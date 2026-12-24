import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'interactive_surface.dart';

/// Bottom action row of the mobile guess and result screens (A9.1a, designs
/// 9 / 10): an optional 54x54 light-bulb button (opens the hints sheet, with a
/// count badge) and the 54 px high primary button. Adds the device's bottom
/// inset to the 24 px bottom padding.
class MobileActionBar extends StatelessWidget {
  const MobileActionBar({
    super.key,
    required this.primaryLabel,
    required this.onPrimary,
    this.primaryFocusNode,
    this.primaryTargetKey,
    this.hintsLabel,
    this.onHints,
    this.hintCount = 0,
    this.topPadding = AppSpacing.s12,
    this.bottomPadding = AppSpacing.s24,
  });

  final String primaryLabel;

  /// null = disabled.
  final VoidCallback? onPrimary;
  final FocusNode? primaryFocusNode;

  /// Lets the first-game tour (A11.0b) find the primary button.
  final GlobalKey? primaryTargetKey;

  /// Spoken label of the bulb button; null or [onHints] null = no bulb.
  final String? hintsLabel;
  final VoidCallback? onHints;

  /// Hints revealed so far (badge on the bulb; 0 = no badge).
  final int hintCount;
  final double topPadding;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSizes.mobileSidePadding,
        topPadding,
        AppSizes.mobileSidePadding,
        bottomPadding + pad.bottom,
      ),
      child: Row(
        children: [
          if (onHints != null && hintsLabel != null) ...[
            _BulbButton(label: hintsLabel!, count: hintCount, onTap: onHints!),
            const SizedBox(width: AppSpacing.s10),
          ],
          Expanded(
            child: _Targeted(
              targetKey: primaryTargetKey,
              child: InteractiveSurface(
                key: const ValueKey('mobile-submit'),
                semanticLabel: primaryLabel,
                focusNode: primaryFocusNode,
                onTap: onPrimary,
                radius: AppRadius.button,
                builder: (context, hovered) => Container(
                  height: AppSizes.mobileSubmitHeight,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.s16,
                  ),
                  decoration: BoxDecoration(
                    color: hovered ? AppColors.accentLight : AppColors.accent,
                    borderRadius: BorderRadius.circular(AppRadius.button),
                  ),
                  child: Text(
                    primaryLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.button.copyWith(
                      fontSize: 22,
                      color: AppColors.onAccent,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Targeted extends StatelessWidget {
  const _Targeted({required this.targetKey, required this.child});

  final GlobalKey? targetKey;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      targetKey == null ? child : KeyedSubtree(key: targetKey, child: child);
}

class _BulbButton extends StatelessWidget {
  const _BulbButton({
    required this.label,
    required this.count,
    required this.onTap,
  });

  final String label;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InteractiveSurface(
      semanticLabel: label,
      onTap: onTap,
      radius: AppRadius.button,
      builder: (context, hovered) => SizedBox(
        width: AppSizes.mobileSubmitHeight,
        height: AppSizes.mobileSubmitHeight,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppRadius.button),
                  border: Border.all(
                    width: AppSizes.borderWidth,
                    color: hovered
                        ? AppColors.accentText
                        : AppColors.borderStrong,
                  ),
                ),
                child: const Icon(
                  LucideIcons.lightbulb,
                  size: 20,
                  color: AppColors.accentText,
                ),
              ),
            ),
            if (count > 0)
              Positioned(
                top: -AppSpacing.s4,
                right: -AppSpacing.s4,
                child: Container(
                  key: const ValueKey('hint-count-badge'),
                  constraints: const BoxConstraints(
                    minWidth: 20,
                    minHeight: 20,
                  ),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  decoration: BoxDecoration(
                    color: AppColors.accent,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    '$count',
                    style: AppTextStyles.tiny.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.onAccent,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
