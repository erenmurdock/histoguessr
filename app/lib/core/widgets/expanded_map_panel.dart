import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../theme/app_colors.dart';
import '../theme/app_opacity.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import 'app_icon_button.dart';

/// Already-localized texts of [ExpandedMapPanel].
class ExpandedMapPanelLabels {
  const ExpandedMapPanelLabels({
    required this.larger,
    required this.smaller,
    required this.close,
    required this.semanticLabel,
  });

  final String larger;
  final String smaller;
  final String close;

  /// Semantics label of the whole panel.
  final String semanticLabel;
}

/// Frame of the enlarged map (A5.3c): rounded, bordered, shadowed, with a
/// small button group at the top edge (larger / smaller / close). Esc closes
/// it; on open the focus enters the panel.
///
/// The map itself is [child] (a `WhereMapBox` that keeps the single map
/// instance). With [size] the panel animates to that size (200 ms, none when
/// the platform asks to reduce motion); without it the panel fills its
/// parent (full-screen mode, only the close button).
class ExpandedMapPanel extends StatelessWidget {
  const ExpandedMapPanel({
    super.key,
    required this.child,
    required this.labels,
    required this.onClose,
    this.size,
    this.onLarger,
    this.onSmaller,
    this.showSizeButtons = true,
  });

  final Widget child;
  final ExpandedMapPanelLabels labels;
  final VoidCallback onClose;
  final Size? size;

  /// null = disabled (already at the largest / smallest level).
  final VoidCallback? onLarger;
  final VoidCallback? onSmaller;
  final bool showSizeButtons;

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      onClose();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : AppSizes.guessMapPanelAnimation;
    final body = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.r14),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadow.withValues(alpha: AppOpacity.panelShadow),
            blurRadius: AppSizes.guessMapPanelShadowBlur,
          ),
        ],
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          child,
          Positioned(
            top: AppSpacing.s8,
            left: AppSpacing.s8,
            child: PointerInterceptor(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (showSizeButtons) ...[
                    AppIconButton(
                      key: const ValueKey('map-panel-larger'),
                      icon: LucideIcons.arrowUpLeft,
                      semanticLabel: labels.larger,
                      size: AppIconButtonSize.small36,
                      onPressed: onLarger,
                    ),
                    const SizedBox(width: AppSpacing.s8),
                    AppIconButton(
                      key: const ValueKey('map-panel-smaller'),
                      icon: LucideIcons.arrowDownRight,
                      semanticLabel: labels.smaller,
                      size: AppIconButtonSize.small36,
                      onPressed: onSmaller,
                    ),
                    const SizedBox(width: AppSpacing.s8),
                  ],
                  AppIconButton(
                    key: const ValueKey('map-panel-close'),
                    icon: LucideIcons.x,
                    semanticLabel: labels.close,
                    size: AppIconButtonSize.small36,
                    onPressed: onClose,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Semantics(
        container: true,
        label: labels.semanticLabel,
        child: size == null
            ? SizedBox.expand(key: const ValueKey('map-panel'), child: body)
            : AnimatedContainer(
                key: const ValueKey('map-panel'),
                duration: duration,
                curve: Curves.easeOut,
                width: size!.width,
                height: size!.height,
                child: body,
              ),
      ),
    );
  }
}
