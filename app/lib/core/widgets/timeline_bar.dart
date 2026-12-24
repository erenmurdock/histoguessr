import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_text_styles.dart';
import '../year/timeline_layout.dart';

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
