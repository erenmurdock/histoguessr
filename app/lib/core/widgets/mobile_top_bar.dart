import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';

/// Top bar of the mobile guess and result screens (A9.1a, designs 9 / 10):
/// 56 px high (plus the device's top inset), 16 px side padding, 1 px bottom
/// line. Left: the round; middle: "Score" and the total; right (guessing
/// only): the countdown pill. No logo and no menu on a phone's play screen.
class MobileTopBar extends StatelessWidget {
  const MobileTopBar({
    super.key,
    required this.roundText,
    required this.scoreLabel,
    required this.scoreText,
    this.timeText,
    this.timeSemanticLabel,
    this.scoreSemanticLabel,
    this.help,
  });

  final String roundText;
  final String scoreLabel;
  final String scoreText;

  /// "01:24"; null = no pill (untimed round, or the result).
  final String? timeText;
  final String? timeSemanticLabel;
  final String? scoreSemanticLabel;

  /// Small "How to play?" button after the round text (A11.0b); null = none.
  final Widget? help;

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return Container(
      padding: EdgeInsets.only(top: pad.top, left: pad.left, right: pad.right),
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(
            width: AppSizes.borderWidth,
            color: AppColors.border,
          ),
        ),
      ),
      child: SizedBox(
        height: AppSizes.mobileHeaderHeight,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSizes.mobileSidePadding,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  roundText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.labelSmall.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (help != null) ...[
                const SizedBox(width: AppSpacing.s8),
                help!,
                const SizedBox(width: AppSpacing.s8),
              ],
              Semantics(
                container: true,
                excludeSemantics: true,
                label: scoreSemanticLabel ?? '$scoreLabel $scoreText',
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      scoreLabel,
                      style: AppTextStyles.labelSmall.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.s6),
                    Text(
                      scoreText,
                      maxLines: 1,
                      style: AppTextStyles.labelSmall.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              if (timeText != null) ...[
                const SizedBox(width: AppSpacing.s12),
                _TimePill(text: timeText!, semanticLabel: timeSemanticLabel),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TimePill extends StatelessWidget {
  const _TimePill({required this.text, this.semanticLabel});

  final String text;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: semanticLabel ?? text,
      child: Container(
        padding: const EdgeInsets.symmetric(
          vertical: AppSpacing.s6,
          horizontal: AppSpacing.s10,
        ),
        decoration: BoxDecoration(
          color: AppColors.surfaceRaised,
          borderRadius: BorderRadius.circular(AppRadius.small),
          border: Border.all(
            width: AppSizes.borderWidth,
            color: AppColors.borderStrong,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              LucideIcons.clock,
              size: AppSizes.icon14,
              color: AppColors.accentText,
            ),
            const SizedBox(width: AppSpacing.s6),
            Text(
              text,
              maxLines: 1,
              style: AppTextStyles.labelSmall.copyWith(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.accentText,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
