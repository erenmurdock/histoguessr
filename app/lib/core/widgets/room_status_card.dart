import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_page_theme.dart';
import '../theme/app_radius.dart';
import '../theme/app_room_theme.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'flap_number.dart';
import 'round_boxes.dart';

/// "Time 0:48" or "Next 0:07" on leaves; red in the last seconds (A13.6).
class RoomClock extends StatelessWidget {
  const RoomClock({
    super.key,
    required this.label,
    required this.text,
    required this.semanticLabel,
    this.urgent = false,
    this.phone = false,
  });

  final String label;

  /// "0:48".
  final String text;
  final String semanticLabel;
  final bool urgent;
  final bool phone;

  static TextStyle labelStyle({bool phone = false, bool urgent = false}) =>
      AppPageText.body(
        phone ? 15 : 16,
        weight: FontWeight.w700,
        height: 1.2,
        color: urgent ? AppColors.danger : AppColors.textPrimary,
      );

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Flexible(
        child: ExcludeSemantics(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: labelStyle(phone: phone, urgent: urgent),
          ),
        ),
      ),
      const SizedBox(width: AppSpacing.s8),
      FlapNumber(
        key: const ValueKey('room-clock'),
        text: text,
        size: phone ? FlapSize.phoneSmall : FlapSize.small,
        separatorColor: AppColors.textPrimary,
        semanticLabel: semanticLabel,
        urgent: urgent,
        animate: false,
      ),
    ],
  );
}

/// First card of the desktop's side column: the round boxes and the clock.
class RoomStatusCard extends StatelessWidget {
  const RoomStatusCard({
    super.key,
    required this.round,
    required this.roundCount,
    required this.roundsSemantic,
    required this.clock,
    required this.height,
    required this.horizontalPadding,
  });

  final int round;
  final int roundCount;
  final String roundsSemantic;
  final RoomClock clock;
  final double height;
  final double horizontalPadding;

  /// Whether the large boxes fit beside the clock with its whole label.
  bool _wide(double room) {
    final label = TextPainter(
      text: TextSpan(text: clock.label, style: RoomClock.labelStyle()),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final boxes =
        roundCount * AppSizes.roundBoxWidth + (roundCount - 1) * AppSpacing.s6;
    final fits =
        boxes + 3 * AppSpacing.s8 + label.width + AppRoomSizes.clockBoard <=
        room;
    label.dispose();
    return fits;
  }

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('room-status'),
    height: height,
    padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.card),
    ),
    child: LayoutBuilder(
      builder: (context, box) => Row(
        children: [
          RoundBoxes(
            current: round,
            total: roundCount,
            semanticLabel: roundsSemantic,
            phone: !_wide(box.maxWidth),
          ),
          const SizedBox(width: AppSpacing.s8),
          Expanded(
            child: Align(alignment: Alignment.centerRight, child: clock),
          ),
        ],
      ),
    ),
  );
}

/// White bar on top of the phone's game pages: the round boxes, an optional
/// text ("3 / 8 guessed") and the clock.
class RoomPhoneBar extends StatelessWidget {
  const RoomPhoneBar({
    super.key,
    required this.round,
    required this.roundCount,
    required this.roundsSemantic,
    required this.clock,
    this.text,
    this.textSemantic,
  });

  final int round;
  final int roundCount;
  final String roundsSemantic;
  final Widget clock;
  final String? text;
  final String? textSemantic;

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
                current: round,
                total: roundCount,
                semanticLabel: roundsSemantic,
                phone: true,
              ),
              const SizedBox(width: AppSpacing.s10),
              if (text case final t?) ...[
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      t,
                      key: const ValueKey('room-guessed-count'),
                      semanticsLabel: textSemantic,
                      style: AppTextStyles.phoneTab.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.s10),
                clock,
              ] else
                Expanded(
                  child: Align(alignment: Alignment.centerRight, child: clock),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
