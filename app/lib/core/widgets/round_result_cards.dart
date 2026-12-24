import 'package:flutter/material.dart';

import '../format/score_format.dart';
import '../map/guess_map.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../theme/card_density.dart';
import '../year/timeline_layout.dart';
import 'app_card.dart';
import 'score_bar.dart';
import 'where_map_box.dart';

/// Big "this round" score card of the round result screen (A5.4).
///
/// [progress] (0..1) counts the number up from 0; [score] is the final value.
class RoundScoreCard extends StatelessWidget {
  const RoundScoreCard({
    super.key,
    required this.title,
    required this.score,
    required this.outOf,
    required this.languageCode,
    this.penaltyText,
    this.progress = const AlwaysStoppedAnimation(1),
    this.density = CardDensity.normal,
  });

  final String title;
  final int score;
  final String outOf;

  /// Short windows (A5.4): tight = less padding; tiny = one line
  /// ("Bu tur 6.969 / 10.000") with a small score.
  final CardDensity density;
  final String languageCode;

  /// "İpucu cezası −1.000"; null = no hint was used.
  final String? penaltyText;
  final Animation<double> progress;

  @override
  Widget build(BuildContext context) {
    final muted = AppTextStyles.bodySmall.copyWith(color: AppColors.textMuted);
    Widget scoreText(TextStyle style) => AnimatedBuilder(
      animation: progress,
      builder: (context, _) => Text(
        formatScore((score * progress.value).round(), languageCode),
        key: const ValueKey('round-score'),
        style: style,
      ),
    );
    final penalty = penaltyText == null
        ? null
        : Text(penaltyText!, key: const ValueKey('hint-penalty'), style: muted);

    if (density.isTiny) {
      return AppCard(
        padding: const EdgeInsets.symmetric(
          vertical: AppSpacing.s12,
          horizontal: AppSpacing.s14,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(title, style: muted),
                const SizedBox(width: AppSpacing.s8),
                scoreText(AppTextStyles.scoreCompact),
                const SizedBox(width: AppSpacing.s8),
                Text(outOf, style: muted),
              ],
            ),
            if (penalty != null) ...[
              const SizedBox(height: AppSpacing.s4),
              penalty,
            ],
          ],
        ),
      );
    }

    return AppCard(
      padding: EdgeInsets.symmetric(
        vertical: density.isTight ? AppSpacing.s16 : AppSpacing.s24,
        horizontal: density.isTight ? AppSpacing.s14 : AppSpacing.s20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: muted),
          const SizedBox(height: AppSpacing.s4),
          scoreText(
            AppTextStyles.scoreHero.copyWith(color: AppColors.accentText),
          ),
          const SizedBox(height: AppSpacing.s4),
          Text(outOf, style: muted),
          if (penalty != null) ...[
            const SizedBox(height: AppSpacing.s8),
            penalty,
          ],
        ],
      ),
    );
  }
}

/// Title + "2.954 / 5.000" + the 8 px progress bar shared by the Time and
/// Location cards.
class ResultCardHeader extends StatelessWidget {
  const ResultCardHeader({
    super.key,
    required this.title,
    required this.valueText,
    required this.score,
    required this.barSemanticLabel,
    this.progress = const AlwaysStoppedAnimation(1),
    this.density = CardDensity.normal,
  });

  final String title;
  final String valueText;
  final int score;
  final String barSemanticLabel;
  final Animation<double> progress;
  final CardDensity density;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Flexible(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  style: density.isTiny
                      ? AppTextStyles.title3Compact
                      : AppTextStyles.title3,
                ),
              ),
            ),
            Text(
              valueText,
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textMuted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        SizedBox(height: density.isTiny ? AppSpacing.s8 : AppSpacing.s10),
        AnimatedBuilder(
          animation: progress,
          builder: (context, _) => ScoreBar(
            value: score * progress.value,
            height: AppSizes.resultBarHeight,
            semanticLabel: barSemanticLabel,
          ),
        ),
      ],
    );
  }
}

/// Already-localized texts of [TimelineBar].
class TimelineTexts {
  const TimelineTexts({
    required this.guessCaption,
    required this.actualCaption,
    required this.guessYear,
    required this.actualYear,
    required this.axisStart,
    required this.axisEnd,
  });

  /// "Tahmin" / "Gerçek" above the markers.
  final String guessCaption;
  final String actualCaption;

  /// Years under the markers; [guessYear] null = no guess.
  final String? guessYear;
  final String actualYear;

  /// Round years at both ends of the axis.
  final String axisStart;
  final String axisEnd;
}

/// 54 px timeline: a thin line, the guess marker (background fill, text
/// border), the actual marker (accent) and, for an answer range, a band.
///
/// Label collisions are resolved by measurement (TextPainter): the two marker
/// labels are pushed apart (the markers stay put), an axis-end year that would
/// touch a marker's year is hidden, and on an exact hit only the actual label
/// is shown (the guess marker sits underneath).
class TimelineBar extends StatelessWidget {
  const TimelineBar({super.key, required this.layout, required this.texts});

  final TimelineLayout layout;
  final TimelineTexts texts;

  static const double _captionTop = 0;
  static const double _lineY = 25; // A12.1: clears the taller Barlow captions
  static const double _yearTop = 34;
  static const double _gap = 6;
  static const double _bandHeight = 6;

  static TextStyle _captionStyle(Color c) =>
      AppTextStyles.tiny.copyWith(color: c);
  static TextStyle _yearStyle(Color c) =>
      AppTextStyles.caption.copyWith(fontWeight: FontWeight.w600, color: c);
  static TextStyle get _axisStyle =>
      AppTextStyles.tiny.copyWith(color: AppColors.textMuted);

  static double _measure(String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final w = painter.width;
    painter.dispose();
    return w.ceilToDouble() + 1;
  }

  @override
  Widget build(BuildContext context) {
    const m = AppSizes.timelineMarker;
    return ExcludeSemantics(
      child: SizedBox(
        height: AppSizes.timelineHeight,
        child: LayoutBuilder(
          builder: (context, box) {
            final w = box.maxWidth;
            double x(double ratio) => ratio * w;

            final showGuessLabel = layout.guessRatio != null && !layout.exact;
            final guessX = layout.guessRatio == null
                ? null
                : x(layout.guessRatio!);
            final actualX = x(layout.answerRatio);

            final entries = <_LabelEntry>[
              if (showGuessLabel)
                _LabelEntry(
                  center: guessX!,
                  caption: texts.guessCaption,
                  year: texts.guessYear ?? '',
                  captionStyle: _captionStyle(AppColors.textMuted),
                  yearStyle: _yearStyle(AppColors.textPrimary),
                ),
              _LabelEntry(
                center: actualX,
                caption: texts.actualCaption,
                year: texts.actualYear,
                captionStyle: _captionStyle(AppColors.accentText),
                yearStyle: _yearStyle(AppColors.accentText),
              ),
            ]..sort((p, q) => p.center.compareTo(q.center));

            final spans = placeMarkerLabels(
              axisWidth: w,
              centers: [for (final e in entries) e.center],
              widths: [for (final e in entries) e.boxWidth],
              gap: _gap,
            );

            // Axis-end years vanish when they would touch a marker year.
            final startW = _measure(texts.axisStart, _axisStyle);
            final endW = _measure(texts.axisEnd, _axisStyle);
            final startSpan = LabelSpan(0, startW);
            final endSpan = LabelSpan(w - endW, endW);
            var hideStart = false;
            var hideEnd = false;
            for (var i = 0; i < entries.length; i++) {
              final yearSpan = LabelSpan(
                spans[i].left + (spans[i].width - entries[i].yearWidth) / 2,
                entries[i].yearWidth,
              );
              if (yearSpan.overlaps(startSpan, gap: _gap)) hideStart = true;
              if (yearSpan.overlaps(endSpan, gap: _gap)) hideEnd = true;
            }

            Widget marker(Key key, double cx, Color fill, Border? border) =>
                Positioned(
                  key: key,
                  left: cx - m / 2,
                  top: _lineY - m / 2,
                  width: m,
                  height: m,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: fill,
                      shape: BoxShape.circle,
                      border: border,
                    ),
                  ),
                );

            return Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: _lineY - AppSizes.timelineLineThickness / 2,
                  height: AppSizes.timelineLineThickness,
                  child: const ColoredBox(color: AppColors.border),
                ),
                if (layout.bandStartRatio != null)
                  Positioned(
                    key: const ValueKey('timeline-band'),
                    left: x(layout.bandStartRatio!),
                    width: x(layout.bandEndRatio!) - x(layout.bandStartRatio!),
                    top: _lineY - _bandHeight / 2,
                    height: _bandHeight,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.marker.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                    ),
                  ),
                // The guess marker first: on an exact hit the actual one
                // covers it.
                if (guessX != null)
                  marker(
                    const ValueKey('timeline-guess'),
                    guessX,
                    AppColors.surface,
                    Border.all(width: 2, color: AppColors.textPrimary),
                  ),
                marker(
                  const ValueKey('timeline-actual'),
                  actualX,
                  AppColors.marker,
                  Border.all(width: 1, color: AppColors.onMarker),
                ),
                for (var i = 0; i < entries.length; i++) ...[
                  Positioned(
                    left:
                        spans[i].left +
                        (spans[i].width - entries[i].captionWidth) / 2,
                    top: _captionTop,
                    child: Text(
                      entries[i].caption,
                      maxLines: 1,
                      softWrap: false,
                      style: entries[i].captionStyle,
                    ),
                  ),
                  Positioned(
                    left:
                        spans[i].left +
                        (spans[i].width - entries[i].yearWidth) / 2,
                    top: _yearTop,
                    child: Text(
                      entries[i].year,
                      maxLines: 1,
                      softWrap: false,
                      style: entries[i].yearStyle,
                    ),
                  ),
                ],
                if (!hideStart)
                  Positioned(
                    left: 0,
                    bottom: 0,
                    child: Text(
                      texts.axisStart,
                      maxLines: 1,
                      softWrap: false,
                      style: _axisStyle,
                    ),
                  ),
                if (!hideEnd)
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Text(
                      texts.axisEnd,
                      maxLines: 1,
                      softWrap: false,
                      style: _axisStyle,
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _LabelEntry {
  _LabelEntry({
    required this.center,
    required this.caption,
    required this.year,
    required this.captionStyle,
    required this.yearStyle,
  }) : captionWidth = TimelineBar._measure(caption, captionStyle),
       yearWidth = TimelineBar._measure(year, yearStyle);

  final double center;
  final String caption;
  final String year;
  final TextStyle captionStyle;
  final TextStyle yearStyle;
  final double captionWidth;
  final double yearWidth;

  double get boxWidth => captionWidth > yearWidth ? captionWidth : yearWidth;
}

/// "Time" card: score header, timeline and the one-line verdict.
class TimeResultCard extends StatelessWidget {
  const TimeResultCard({
    super.key,
    required this.title,
    required this.valueText,
    required this.score,
    required this.barSemanticLabel,
    required this.layout,
    required this.timelineTexts,
    required this.summary,
    this.progress = const AlwaysStoppedAnimation(1),
    this.density = CardDensity.normal,
  });

  final CardDensity density;
  final String title;
  final String valueText;
  final int score;
  final String barSemanticLabel;
  final TimelineLayout layout;
  final TimelineTexts timelineTexts;

  /// "3 yıl fark." etc., already joined with the recent-period note.
  final String summary;
  final Animation<double> progress;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.all(density.cardPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ResultCardHeader(
            title: title,
            valueText: valueText,
            score: score,
            barSemanticLabel: barSemanticLabel,
            progress: progress,
            density: density,
          ),
          SizedBox(height: density.innerGap),
          TimelineBar(layout: layout, texts: timelineTexts),
          const SizedBox(height: AppSpacing.s8),
          Text(
            summary,
            key: const ValueKey('year-summary'),
            style: AppTextStyles.bodySmall.copyWith(color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}

/// "Location" card: score header, the result map (11:6) and the distance line.
/// The map itself is the shared [WhereMapBox] in result mode; a placeholder
/// is shown while it lives in the enlarged panel.
class LocationResultCard extends StatelessWidget {
  const LocationResultCard({
    super.key,
    required this.title,
    required this.valueText,
    required this.score,
    required this.barSemanticLabel,
    required this.config,
    required this.mapBuilder,
    required this.controller,
    required this.mapKey,
    required this.mapSemanticLabel,
    required this.mapSemanticValue,
    required this.mapSemanticHint,
    required this.zoomInLabel,
    required this.zoomOutLabel,
    this.summary,
    this.density = CardDensity.normal,
    this.expandButton,
    this.mapExpanded = false,
    this.expandedPlaceholder = '',
    this.progress = const AlwaysStoppedAnimation(1),
  });

  final String title;
  final String valueText;
  final int score;
  final String barSemanticLabel;
  final GuessMapConfig config;
  final GuessMapBuilder mapBuilder;
  final GuessMapController controller;
  final GlobalKey mapKey;
  final String mapSemanticLabel;
  final String mapSemanticValue;
  final String mapSemanticHint;
  final String zoomInLabel;
  final String zoomOutLabel;

  /// "Tahminin doğru konumdan yaklaşık 329 km uzakta." / "Tahmin yapılmadı.";
  /// null = hidden (short windows; the text stays in Semantics).
  final String? summary;

  final CardDensity density;

  /// "Enlarge map" button at the map's top left; null = none.
  final Widget? expandButton;
  final bool mapExpanded;
  final String expandedPlaceholder;
  final Animation<double> progress;

  @override
  Widget build(BuildContext context) {
    final mapBox = mapExpanded
        ? Container(
            key: const ValueKey('result-map-placeholder'),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.surfaceRaised,
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(
                width: AppSizes.borderWidth,
                color: AppColors.borderStrong,
              ),
            ),
            child: Text(
              expandedPlaceholder,
              style: AppTextStyles.caption.copyWith(color: AppColors.textMuted),
            ),
          )
        : WhereMapBox(
            key: mapKey,
            config: config,
            mapBuilder: mapBuilder,
            controller: controller,
            semanticLabel: mapSemanticLabel,
            semanticValue: mapSemanticValue,
            semanticHint: mapSemanticHint,
            zoomInLabel: zoomInLabel,
            zoomOutLabel: zoomOutLabel,
            interactive: false,
            onDropAtCenter: (_) {},
            expandButton: expandButton,
          );
    final gap = SizedBox(
      height: density.isTiny ? AppSpacing.s8 : AppSpacing.s12,
    );
    return AppCard(
      padding: EdgeInsets.all(density.cardPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ResultCardHeader(
            title: title,
            valueText: valueText,
            score: score,
            barSemanticLabel: barSemanticLabel,
            progress: progress,
            density: density,
          ),
          gap,
          // 11:6 by design; a very short window uses a fixed 160 px map (the
          // enlarged panel is the working area).
          if (density.isTiny)
            SizedBox(height: AppSizes.whereMapTinyHeight, child: mapBox)
          else
            AspectRatio(
              aspectRatio: AppSizes.resultMapAspectRatio,
              child: mapBox,
            ),
          if (summary != null) ...[
            gap,
            Text(
              summary!,
              key: const ValueKey('distance-summary'),
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
