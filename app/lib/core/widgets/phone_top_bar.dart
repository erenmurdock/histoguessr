import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'flap_number.dart';
import 'round_boxes.dart';

/// Top row of the phone play screens (A12.2, `PastPinTelefon`): white, 60 px
/// high (plus the device's top inset). Left: the round boxes; middle: the
/// score on small dark leaves; right: the yellow countdown chip (only in a
/// timed round while guessing).
class PhoneTopBar extends StatelessWidget {
  const PhoneTopBar({
    super.key,
    required this.round,
    required this.roundCount,
    required this.roundsSemantic,
    required this.scoreText,
    required this.scoreSemantic,
    this.roundDone = false,
    this.timeText,
    this.timeSemantic,
  });

  final int round;
  final int roundCount;
  final String roundsSemantic;
  final bool roundDone;

  /// "6.969" (grouped).
  final String scoreText;
  final String scoreSemantic;

  /// "0:48"; null = no chip.
  final String? timeText;
  final String? timeSemantic;

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: AppColors.surface,
      child: Padding(
        padding: EdgeInsets.only(
          top: pad.top,
          left: pad.left + AppSizes.phoneTopBarPaddingX,
          right: pad.right + AppSizes.phoneTopBarPaddingX,
        ),
        child: SizedBox(
          height: AppSizes.phoneTopBarHeight,
          child: Row(
            children: [
              RoundBoxes(
                key: const ValueKey('phone-round-boxes'),
                current: round,
                total: roundCount,
                semanticLabel: roundsSemantic,
                phone: true,
                allDone: roundDone,
              ),
              const Spacer(),
              FlapNumber(
                key: const ValueKey('phone-score-flaps'),
                text: scoreText,
                minSlots: 5,
                size: FlapSize.phoneSmall,
                separatorColor: AppColors.textPrimary,
                semanticLabel: scoreSemantic,
              ),
              if (timeText != null) ...[
                const Spacer(),
                Semantics(
                  container: true,
                  excludeSemantics: true,
                  label: timeSemantic ?? timeText,
                  child: Container(
                    key: const ValueKey('phone-time'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.s10,
                      vertical: AppSpacing.s6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.accent,
                      borderRadius: BorderRadius.circular(AppRadius.flap),
                    ),
                    child: Text(timeText!, style: AppTextStyles.phoneTime),
                  ),
                ),
              ] else
                const Spacer(),
            ],
          ),
        ),
      ),
    );
  }
}
