import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../year/year_scale.dart';
import 'app_button.dart';
import 'dock_year_slider.dart';
import 'flap_number.dart';
import 'round_boxes.dart';
import 'score_bar.dart';
import 'time_chip.dart';
import 'year_slider_card.dart';

/// A card of the desktop guess screen's side column (A12.2): white, or navy
/// ([dark]) for the year / round score. No border, no shadow.
class GuessSideCard extends StatelessWidget {
  const GuessSideCard({
    super.key,
    required this.child,
    required this.padding,
    this.dark = false,
  });

  final Widget child;
  final EdgeInsets padding;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: dark ? AppColors.dock : AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: child,
    );
  }
}

/// Title row of a side card: title (Barlow Condensed), an optional inline
/// text after it and a muted text on the right ("5.000 puan"). A missing
/// [title] keeps it in Semantics only (low windows).
class SideCardHeader extends StatelessWidget {
  const SideCardHeader({
    super.key,
    required this.title,
    this.showTitle = true,
    this.trailing,
    this.dark = false,
    this.small = false,
  });

  final String title;
  final bool showTitle;
  final String? trailing;
  final bool dark;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final titleStyle =
        (small ? AppTextStyles.sideTitleSmall : AppTextStyles.sideTitle)
            .copyWith(color: dark ? AppColors.onDock : AppColors.textPrimary);
    final muted = AppTextStyles.sideMuted.copyWith(
      color: dark ? AppColors.onDockMuted : AppColors.textSecondary,
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: showTitle
              ? Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: titleStyle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                )
              : const SizedBox.shrink(),
        ),
        if (trailing != null) ...[
          const SizedBox(width: AppSpacing.s8),
          Text(trailing!, style: muted, maxLines: 1),
        ],
      ],
    );
  }
}

/// Header of the "Nerede?" card: the title, the place (or the "click the
/// map" hint) and "5.000 puan". The place stays on the title row when it
/// fits there whole; otherwise it gets its own line (up to two lines), it
/// is never cut short.
class WhereHeader extends StatelessWidget {
  const WhereHeader({
    super.key,
    required this.title,
    required this.place,
    this.points,
    this.showTitle = true,
  });

  final String title;
  final String place;
  final String? points;
  final bool showTitle;

  static double _width(String text, TextStyle style) {
    final p = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    return p.width;
  }

  @override
  Widget build(BuildContext context) {
    const placeStyle = AppTextStyles.sideMuted;
    final placeText = Text(
      place,
      key: const ValueKey('where-place'),
      style: placeStyle,
      maxLines: 2,
      softWrap: true,
    );
    if (!showTitle) return placeText;
    return LayoutBuilder(
      builder: (context, box) {
        const gap = AppSpacing.s8;
        final pointsWidth = points == null
            ? 0.0
            : _width(points!, AppTextStyles.sideMuted) + gap;
        final inline =
            _width(title, AppTextStyles.sideTitle) +
                gap +
                _width(place, placeStyle) +
                pointsWidth <=
            box.maxWidth;
        final titleText = Semantics(
          header: true,
          child: Text(title, style: AppTextStyles.sideTitle, maxLines: 1),
        );
        final pointsText = points == null
            ? null
            : Text(points!, style: AppTextStyles.sideMuted, maxLines: 1);
        if (inline) {
          return SizedBox(
            height: AppSizes.desktopCardTitleRow,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                titleText,
                const SizedBox(width: gap),
                Expanded(child: placeText),
                if (pointsText != null) ...[
                  const SizedBox(width: gap),
                  pointsText,
                ],
              ],
            ),
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: AppSizes.desktopCardTitleRow,
              child: Row(
                children: [
                  Expanded(child: titleText),
                  ?pointsText,
                ],
              ),
            ),
            placeText,
          ],
        );
      },
    );
  }
}

/// Header of a white result card ("Zaman" / "Konum"): title, "3.573 / 5.000"
/// and the points bar.
class ResultPartHeader extends StatelessWidget {
  const ResultPartHeader({
    super.key,
    required this.title,
    required this.valueText,
    required this.score,
    required this.barSemanticLabel,
    this.small = false,
    this.note,
    this.noteKey,
    this.fill,
  });

  /// Bar fill growing in (A12.3 result sequence).
  final Animation<double>? fill;

  final String title;
  final String valueText;
  final int score;
  final String barSemanticLabel;
  final bool small;

  /// Short muted text right after the title ("7 yıl fark"); cut with an
  /// ellipsis before it can push the score.
  final String? note;
  final Key? noteKey;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: small ? 26 : AppSizes.desktopCardTitleRow,
          child: Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Semantics(
                        header: true,
                        child: Text(
                          title,
                          style: small
                              ? AppTextStyles.sideTitleSmall
                              : AppTextStyles.sideTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    if (note != null) ...[
                      const SizedBox(width: AppSpacing.s8),
                      Flexible(
                        child: Text(
                          note!,
                          key: noteKey,
                          style: AppTextStyles.sideMuted,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.s8),
              Text(valueText, style: AppTextStyles.sideValue, maxLines: 1),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.s8),
        ScoreBar(
          value: score,
          height: AppSizes.resultBarHeight,
          semanticLabel: barSemanticLabel,
          fill: fill,
        ),
      ],
    );
  }
}

/// Texts of [GuessStatusCard].
class GuessStatusLabels {
  const GuessStatusLabels({
    required this.rounds,
    required this.scoreCaption,
    required this.scoreSemantic,
    this.timeSemantic,
  });

  /// "Tur 2 / 5"
  final String rounds;

  /// "Puan", always shown (beside the board or above it).
  final String scoreCaption;
  final String scoreSemantic;
  final String? timeSemantic;
}

/// First side card: the round boxes, the total score on small flaps and,
/// in a timed round, the remaining time. The largest arrangement that fits
/// the card's width is used (big boxes + captions first, then without
/// captions, phone boxes, phone flaps); nothing ever overflows.
class GuessStatusCard extends StatelessWidget {
  const GuessStatusCard({
    super.key,
    required this.round,
    required this.roundCount,
    required this.scoreText,
    required this.labels,
    required this.height,
    required this.horizontalPadding,
    this.finalScoreText = '',
    this.timeText,
    this.timeUrgent = false,
    this.animateScore = true,
  });

  /// Last seconds of the round (A12.3): marker-coloured, pulsing chip.
  final bool timeUrgent;

  /// false: a new total shows at once (skipped / restored result).
  final bool animateScore;

  final int round;
  final int roundCount;
  final String scoreText;

  /// The total the board is about to turn to (`PhoneTopBar`).
  final String finalScoreText;
  final String? timeText;
  final GuessStatusLabels labels;
  final double height;
  final double horizontalPadding;

  static const double _groupGap = AppSpacing.s12;
  static const double _captionGap = AppSpacing.s8;

  static double _boxesWidth(bool phone) {
    final w = phone ? AppSizes.roundBoxPhoneWidth : AppSizes.roundBoxWidth;
    final gap = phone ? AppSpacing.s4 : AppSpacing.s6;
    return 5 * w + 4 * gap;
  }

  static double _textWidth(String text, TextStyle style) {
    final p = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    return p.width;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('status-card'),
      height: height,
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: LayoutBuilder(builder: (context, box) => _row(box.maxWidth)),
    );
  }

  Widget _row(double width) {
    final timed = timeText != null;
    final captionWidth = _textWidth(
      labels.scoreCaption,
      AppTextStyles.overlayLabel,
    );
    double need(bool phoneBoxes, FlapSize flaps, bool above) {
      final board = flapBoardWidth(scoreText, flaps, reserve: finalScoreText)!;
      var w = _boxesWidth(phoneBoxes) + _groupGap;
      w += above
          ? math.max(board, captionWidth)
          : board + _captionGap + captionWidth;
      if (timed) {
        w += _groupGap + TimeChip.widthFor(timeText!);
      }
      return w;
    }

    // The caption is always there: beside the board, or above it when the
    // card is too narrow (small flaps then need the height for both).
    final tall =
        height >= AppSizes.flapSmallHeight + AppSizes.statusCaptionHeight;
    final options = [
      (false, FlapSize.small, false),
      (true, FlapSize.small, false),
      if (tall) (false, FlapSize.small, true),
      if (tall) (true, FlapSize.small, true),
      (true, FlapSize.phoneSmall, true),
    ];
    var chosen = options.last;
    var fits = false;
    for (final o in options) {
      if (need(o.$1, o.$2, o.$3) <= width) {
        chosen = o;
        fits = true;
        break;
      }
    }
    final (phoneBoxes, flaps, above) = chosen;
    final caption = ExcludeSemantics(
      child: Text(
        labels.scoreCaption,
        key: const ValueKey('score-caption'),
        style: above
            ? AppTextStyles.overlayLabel.copyWith(height: 1)
            : AppTextStyles.overlayLabel,
        maxLines: 1,
      ),
    );
    final board = FlapNumber(
      key: const ValueKey('score-flaps'),
      text: scoreText,
      reserve: finalScoreText,
      size: flaps,
      separatorColor: AppColors.textPrimary,
      semanticLabel: labels.scoreSemantic,
      animate: animateScore,
    );
    final right = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (above)
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: AppSizes.statusCaptionHeight,
                child: Center(child: caption),
              ),
              board,
            ],
          )
        else ...[
          caption,
          const SizedBox(width: _captionGap),
          board,
        ],
        if (timed) ...[
          const SizedBox(width: _groupGap),
          TimeChip(
            key: const ValueKey('time-chip'),
            text: timeText!,
            semanticLabel: labels.timeSemantic,
            urgent: timeUrgent,
          ),
        ],
      ],
    );
    final boxes = RoundBoxes(
      key: const ValueKey('status-round-boxes'),
      current: round,
      total: roundCount,
      semanticLabel: labels.rounds,
      phone: phoneBoxes,
    );
    if (!fits) {
      return FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            boxes,
            const SizedBox(width: _groupGap),
            right,
          ],
        ),
      );
    }
    return Row(children: [boxes, const Spacer(), right]);
  }
}

/// Texts of [YearPanel].
class YearPanelLabels {
  const YearPanelLabels({
    required this.year,
    required this.flapSemantic,
    required this.points,
  });

  final YearSliderLabels year;
  final String Function(String year) flapSemantic;

  /// "5.000 puan"
  final String points;
}

/// Navy "Ne zaman?" card body (A12.2): header, era + four year leaves, the
/// year slider and the -10 / -1 / +1 / +10 buttons (all 44 px or taller).
class YearPanel extends StatelessWidget {
  const YearPanel({
    super.key,
    required this.year,
    required this.maxYear,
    required this.onChanged,
    required this.labels,
    required this.flapHeight,
    required this.gap,
    this.showTitle = true,
    this.showPoints = true,
    this.fastFlaps = false,
  });

  /// The board runs through years (A12.3 next round): short leaf turns.
  final bool fastFlaps;

  final int year;
  final int maxYear;
  final ValueChanged<int> onChanged;
  final YearPanelLabels labels;
  final double flapHeight;

  /// Space between the rows.
  final double gap;
  final bool showTitle;
  final bool showPoints;

  @override
  Widget build(BuildContext context) {
    final l = labels.year;
    final scale = YearScale(maxYear);
    final y = scale.clampYear(year);
    final shown = displayYear(y);
    final era = shown.era == YearEra.bc ? l.bc : l.ad;

    Widget step(String text, String semantic, int delta) {
      final next = scale.stepYear(y, delta);
      return Expanded(
        child: AppButton(
          label: text,
          semanticLabel: semantic,
          variant: AppButtonVariant.dock,
          size: AppButtonSize.step,
          fullWidth: true,
          onPressed: next == y ? null : () => onChanged(next),
        ),
      );
    }

    const stepGap = SizedBox(width: AppSpacing.s8);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showTitle || showPoints) ...[
          SizedBox(
            height: AppSizes.desktopCardTitleRow,
            child: SideCardHeader(
              title: l.title,
              showTitle: showTitle,
              trailing: showPoints ? labels.points : null,
              dark: true,
            ),
          ),
          SizedBox(height: gap),
        ],
        SizedBox(
          height: flapHeight,
          child: Row(
            children: [
              SizedBox(
                width: AppSizes.desktopEraWidth,
                child: Text(
                  era,
                  key: const ValueKey('dock-era'),
                  style: AppTextStyles.dockEra,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.visible,
                ),
              ),
              const SizedBox(width: AppSpacing.s8),
              Expanded(
                child: FlapNumber(
                  key: const ValueKey('dock-year-flaps'),
                  text: '${shown.number}',
                  minSlots: 4,
                  size: FlapSize.panel,
                  leafHeight: flapHeight,
                  semanticLabel: labels.flapSemantic(l.format(y)),
                  turnDuration: fastFlaps
                      ? AppMotion.flapTurnFast
                      : AppMotion.flapTurn,
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: gap),
        DockYearSlider(
          year: y,
          maxYear: maxYear,
          labels: l,
          onChanged: onChanged,
        ),
        SizedBox(height: gap),
        Row(
          children: [
            step('−10', l.back10, -10),
            stepGap,
            step('−1', l.back1, -1),
            stepGap,
            step('+1', l.forward1, 1),
            stepGap,
            step('+10', l.forward10, 10),
          ],
        ),
      ],
    );
  }
}

/// Points bar on a navy card (A12.2): label + "3.573 / 5.000" over a yellow
/// fill on a raised navy track.
class DockScoreBar extends StatelessWidget {
  const DockScoreBar({
    super.key,
    required this.label,
    required this.valueText,
    required this.value,
    required this.semanticLabel,
    this.max = 5000,
    this.fill,
  });

  final String label;
  final String valueText;
  final num value;
  final num max;
  final String semanticLabel;

  /// Bar fill growing in (A12.3 result sequence).
  final Animation<double>? fill;

  @override
  Widget build(BuildContext context) {
    final r = ScoreBar.ratio(value, max);
    return Semantics(
      container: true,
      label: semanticLabel,
      value: '${value.round()}/${max.round()}',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: AppTextStyles.sideTitleSmall.copyWith(
                    color: AppColors.onDock,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                valueText,
                style: AppTextStyles.sideValue.copyWith(
                  color: AppColors.onDock,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s6),
          Container(
            height: AppSizes.resultBarHeight,
            decoration: BoxDecoration(
              color: AppColors.dockRaised,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: r,
              heightFactor: 1,
              child: ProgressClip(
                progress: fill,
                child: DecoratedBox(
                  key: const ValueKey('dock-score-bar-fill'),
                  decoration: BoxDecoration(
                    color: AppColors.accent,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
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

/// Navy round score card body (result): the round score on flaps, and on
/// the right (or under it) "/ 10.000 puan" and the hint penalty.
class RoundScorePanel extends StatelessWidget {
  const RoundScorePanel({
    super.key,
    required this.scoreText,
    required this.semanticLabel,
    required this.outOf,
    required this.flapHeight,
    this.penaltyText,
    this.below = false,
    this.blank = false,
    this.animate = true,
  });

  /// Result sequence (A12.3): the leaves are empty until the score turns
  /// in, left to right; [animate] false = at once.
  final bool blank;
  final bool animate;

  final String scoreText;
  final String semanticLabel;

  /// "/ 10.000 puan"
  final String outOf;
  final double flapHeight;

  /// "İpucu −500"; null = no penalty line.
  final String? penaltyText;

  /// true: the texts go under the flaps (wide card), else beside them.
  final bool below;

  @override
  Widget build(BuildContext context) {
    final flaps = SizedBox(
      height: flapHeight,
      child: FlapNumber(
        key: const ValueKey('round-score-flaps'),
        text: scoreText,
        size: FlapSize.panel,
        leafHeight: flapHeight,
        semanticLabel: semanticLabel,
        blank: blank,
        animate: animate,
        stagger: AppMotion.flapStagger,
      ),
    );
    final texts = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: below
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        Text(
          outOf,
          style: AppTextStyles.sideMuted.copyWith(color: AppColors.onDockMuted),
          maxLines: 1,
        ),
        if (penaltyText != null)
          Text(
            penaltyText!,
            key: const ValueKey('round-hint-penalty'),
            style: AppTextStyles.sideMuted.copyWith(color: AppColors.onDock),
            maxLines: 1,
          ),
      ],
    );
    if (below) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          flaps,
          const SizedBox(height: AppSpacing.s8),
          texts,
        ],
      );
    }
    final boardMax = flapPanelBoardWidth(
      scoreText,
      leafHeight: flapHeight,
      leafAspect: AppSizes.flapPanelLeafMaxWidth,
    );
    return Row(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: boardMax),
              child: flaps,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.s12),
        texts,
      ],
    );
  }
}
