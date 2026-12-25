import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'app_button.dart';

/// Bottom action row of the phone play screens (A12.2, A12.4b sizes): an
/// optional white hint button (light bulb, count badge) and the yellow main
/// button ("Tahmin et", "Sonraki tur"). Adds the device's bottom inset.
class PhoneActionRow extends StatelessWidget {
  const PhoneActionRow({
    super.key,
    required this.primaryLabel,
    required this.onPrimary,
    this.primaryFocusNode,
    this.primaryTargetKey,
    this.asideLabel,
    this.asideText = '',
    this.asideIcon = LucideIcons.lightbulb,
    this.onAside,
    this.asideCount = 0,
    this.bottomPadding = AppSizes.phoneActionBottom,
    this.topPadding = AppSizes.phoneActionTop,
    this.horizontalPadding = AppSizes.phoneSideInset,
  });

  final String primaryLabel;

  /// null = disabled.
  final VoidCallback? onPrimary;
  final FocusNode? primaryFocusNode;

  /// Lets the first-game tour find the main button.
  final GlobalKey? primaryTargetKey;

  /// Spoken label of the side button; null or [onAside] null = none.
  final String? asideLabel;

  /// Visible text of the side button ('' = icon only).
  final String asideText;
  final IconData asideIcon;
  final VoidCallback? onAside;

  /// Badge on the side button (0 = none).
  final int asideCount;
  final double bottomPadding;
  final double topPadding;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final primary = AppButton(
      key: const ValueKey('mobile-submit'),
      label: primaryLabel,
      onPressed: onPrimary,
      focusNode: primaryFocusNode,
      size: AppButtonSize.heroPhone,
      fontSize: AppSizes.phoneActionText,
      fullWidth: true,
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(
        horizontalPadding + pad.left,
        topPadding,
        horizontalPadding + pad.right,
        bottomPadding + pad.bottom,
      ),
      child: Row(
        children: [
          if (asideLabel != null && onAside != null) ...[
            _aside(),
            const SizedBox(width: AppSpacing.s10),
          ],
          Expanded(
            child: primaryTargetKey == null
                ? primary
                : KeyedSubtree(key: primaryTargetKey, child: primary),
          ),
        ],
      ),
    );
  }

  Widget _aside() {
    final button = AppButton(
      key: const ValueKey('phone-aside'),
      label: asideText,
      semanticLabel: asideLabel,
      leadingIcon: asideText.isEmpty ? asideIcon : null,
      onPressed: onAside,
      variant: AppButtonVariant.surface,
      size: AppButtonSize.heroPhone,
      fontSize: AppSizes.phoneAsideText,
      fullWidth: true,
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        SizedBox(
          width: asideText.isEmpty
              ? AppSizes.phoneHintWidth
              : AppSizes.phoneAsideWidth,
          child: button,
        ),
        if (asideCount > 0)
          Positioned(
            top: -AppSpacing.s6,
            right: -AppSpacing.s6,
            child: ExcludeSemantics(
              child: Container(
                key: const ValueKey('hint-count-badge'),
                constraints: const BoxConstraints(
                  minWidth: AppSizes.phoneHintBadge,
                  minHeight: AppSizes.phoneHintBadge,
                ),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s4),
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  '$asideCount',
                  style: AppTextStyles.tiny.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.onAccent,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
