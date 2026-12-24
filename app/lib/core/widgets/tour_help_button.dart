import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_opacity.dart';
import '../theme/app_sizes.dart';
import 'app_icon_button.dart';

/// "How to play?" button of the guess screen (A11.0b): a small help icon that
/// reopens the first-game tour. While [highlight] is on (the player has not
/// seen the tour yet) an accent dot pulses a few times on the corner; with
/// reduced motion it is a still dot.
class TourHelpButton extends StatefulWidget {
  const TourHelpButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.highlight = false,
    this.focusNode,
    this.compactHeight = false,
    this.overPhoto = false,
  });

  /// White 48 px button for the box over the guess photo (A12.2).
  final bool overPhoto;

  final String label;
  final VoidCallback onPressed;
  final bool highlight;
  final FocusNode? focusNode;

  /// Desktop top bar: the button keeps its 36 px height instead of the 44 px
  /// hit area, so the bar's measured height (the density tiers) is unchanged.
  final bool compactHeight;

  @override
  State<TourHelpButton> createState() => _TourHelpButtonState();
}

class _TourHelpButtonState extends State<TourHelpButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );
  bool _started = false;

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final animate =
        widget.highlight && !MediaQuery.disableAnimationsOf(context);
    if (animate && !_started) {
      _started = true;
      // A few pulses, then it rests as a still dot (no endless animation).
      _pulse.repeat(count: 3);
    } else if (!animate && _started) {
      _started = false;
      _pulse.stop();
    }
    final stack = Stack(
      clipBehavior: Clip.none,
      children: [
        AppIconButton(
          icon: LucideIcons.circleHelp,
          semanticLabel: widget.label,
          onPressed: widget.onPressed,
          variant: widget.overPhoto
              ? AppIconButtonVariant.surface
              : AppIconButtonVariant.outline,
          size: widget.overPhoto
              ? AppIconButtonSize.large48
              : AppIconButtonSize.small36,
          focusNode: widget.focusNode,
        ),
        if (widget.highlight)
          Positioned(
            top: 0,
            right: 0,
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: AnimatedBuilder(
                  animation: _pulse,
                  builder: (context, _) {
                    final t = animate && _pulse.isAnimating
                        ? _pulse.value
                        : 1.0;
                    return SizedBox(
                      key: const ValueKey('tour-help-dot'),
                      width: AppSizes.tourHelpDot * 2,
                      height: AppSizes.tourHelpDot * 2,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          if (animate && _pulse.isAnimating)
                            Container(
                              width: AppSizes.tourHelpDot * (1 + t),
                              height: AppSizes.tourHelpDot * (1 + t),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.accentText.withValues(
                                  alpha: AppOpacity.halo * (1 - t),
                                ),
                              ),
                            ),
                          Container(
                            width: AppSizes.tourHelpDot,
                            height: AppSizes.tourHelpDot,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.accentText,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
      ],
    );
    return widget.compactHeight ? SizedBox(height: 36, child: stack) : stack;
  }
}
