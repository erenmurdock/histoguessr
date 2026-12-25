import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_page_theme.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import 'flap_number.dart';
import 'inline_score_bar.dart';

/// What a played frame of the day shows (texts from l10n).
class DailyFrameScore {
  const DailyFrameScore({
    required this.scoreText,
    required this.yearScore,
    required this.yearText,
    required this.yearLabel,
    required this.placeScore,
    required this.placeText,
    required this.placeLabel,
  });

  final String scoreText;
  final int yearScore;
  final String yearText;
  final String yearLabel;
  final int placeScore;
  final String placeText;
  final String placeLabel;
}

enum DailyFrameStyle {
  /// A tall frame of the strip.
  tall,

  /// A narrow frame of the phone strip: no room for the bars.
  small,

  /// A row of the phone result.
  row,
}

/// One frame of the daily film strip (A12.4b, designs 02 / 03): its number on
/// a leaf until it is played, then its score with the year and place bars.
/// It never shows a photo: the daily photos stay secret here.
class DailyFrame extends StatelessWidget {
  const DailyFrame({
    super.key,
    required this.number,
    required this.title,
    required this.semanticLabel,
    this.score,
    this.style = DailyFrameStyle.tall,
    this.tight = false,
  });

  /// Narrow desktop frames: less room at the sides.
  final bool tight;

  final int number;

  /// "3. kare".
  final String title;
  final String semanticLabel;

  /// null = not played yet.
  final DailyFrameScore? score;
  final DailyFrameStyle style;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.dock,
          borderRadius: BorderRadius.circular(AppRadius.button),
          border: Border.all(
            color: AppColors.surface,
            width: AppPageSizes.frameWidth,
          ),
        ),
        alignment: Alignment.center,
        child: _content(),
      ),
    );
  }

  Widget _content() {
    final s = score;
    if (s == null) {
      final small = style != DailyFrameStyle.tall;
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: small
              ? AppPageSizes.dailyLeafWidthPhone
              : AppPageSizes.dailyLeafWidth,
          child: FlapBoard(
            text: '$number',
            semanticLabel: '',
            height: small
                ? AppPageSizes.dailyLeafHeightPhone
                : AppPageSizes.dailyLeafHeight,
            expand: true,
          ),
        ),
      );
    }
    final phone = style != DailyFrameStyle.tall;
    final name = Text(
      title,
      maxLines: 1,
      style: AppPageText.body(
        style == DailyFrameStyle.tall
            ? 18
            : style == DailyFrameStyle.row
            ? 14
            : 13,
        weight: FontWeight.w600,
        color: AppColors.roundDone,
      ),
    );
    final value = SizedBox(
      height: style == DailyFrameStyle.tall ? 78 : null,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          s.scoreText,
          maxLines: 1,
          style: AppPageText.display(
            style == DailyFrameStyle.tall
                ? 78
                : style == DailyFrameStyle.row
                ? 32
                : 24,
            color: AppColors.onDock,
            height: 1,
          ),
        ),
      ),
    );
    final bars = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _bar(s.yearLabel, s.yearScore, s.yearText),
        SizedBox(height: phone ? AppSpacing.s4 : AppSpacing.s8),
        _bar(s.placeLabel, s.placeScore, s.placeText),
      ],
    );
    return switch (style) {
      DailyFrameStyle.tall => Padding(
        padding: EdgeInsets.symmetric(
          horizontal: tight ? AppSpacing.s8 : AppSpacing.s18,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            name,
            const SizedBox(height: AppSpacing.s6),
            value,
            const SizedBox(height: AppSpacing.s18),
            bars,
          ],
        ),
      ),
      DailyFrameStyle.small => Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s4),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FittedBox(fit: BoxFit.scaleDown, child: name),
            const SizedBox(height: AppSpacing.s4),
            value,
          ],
        ),
      ),
      DailyFrameStyle.row => Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12),
        child: Row(
          children: [
            SizedBox(width: 48, child: name),
            const SizedBox(width: AppSpacing.s12),
            SizedBox(
              width: 76,
              child: Align(alignment: Alignment.centerRight, child: value),
            ),
            const SizedBox(width: AppSpacing.s12),
            Expanded(child: bars),
          ],
        ),
      ),
    };
  }

  Widget _bar(String label, int value, String text) => InlineScoreBar(
    label: label,
    value: value,
    valueText: text,
    semanticLabel: label,
    onDark: true,
    barHeight: AppPageSizes.dailyScoreBar,
  );
}
