import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_sizes.dart';
import 'flap_number.dart';
import 'round_boxes.dart';
import 'time_chip.dart';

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
    this.finalScoreText = '',
    this.timeText,
    this.timeSemantic,
    this.timeUrgent = false,
    this.animateScore = true,
  });

  /// Last seconds (A12.3): marker-coloured, pulsing chip.
  final bool timeUrgent;

  /// false: a new total shows at once.
  final bool animateScore;

  final int round;
  final int roundCount;
  final String roundsSemantic;

  /// "6.969" (grouped).
  final String scoreText;
  final String scoreSemantic;

  /// The total the board is about to turn to: it keeps that room, so the row
  /// does not move while the total turns.
  final String finalScoreText;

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
              ),
              const Spacer(),
              FlapNumber(
                key: const ValueKey('phone-score-flaps'),
                text: scoreText,
                reserve: finalScoreText,
                size: FlapSize.phoneSmall,
                separatorColor: AppColors.textPrimary,
                semanticLabel: scoreSemantic,
                animate: animateScore,
              ),
              if (timeText != null) ...[
                const Spacer(),
                TimeChip(
                  key: const ValueKey('phone-time'),
                  text: timeText!,
                  semanticLabel: timeSemantic,
                  urgent: timeUrgent,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
