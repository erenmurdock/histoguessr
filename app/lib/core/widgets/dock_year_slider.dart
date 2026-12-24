import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../year/year_scale.dart';
import 'input_modality.dart';
import 'year_slider_card.dart';

/// Year slider on the navy dock (A12.2): a custom-painted track with a ruler
/// and five scale labels, same non-linear [YearScale] as [YearSliderCard].
///
/// Not a Material `Slider`: Material draws its own focus/hover halo after a
/// mouse drag (its `FocusableActionDetector` stays in the traditional
/// highlight mode once the slider holds the focus), which left a frame on
/// the slider after dragging. Here the only ring is ours and it follows
/// [InputModality]: visible after a key press, never after a pointer press.
class DockYearSlider extends StatefulWidget {
  const DockYearSlider({
    super.key,
    required this.year,
    required this.onChanged,
    required this.maxYear,
    required this.labels,
    this.phone = false,
    this.focusNode,
  });

  final int year;
  final ValueChanged<int> onChanged;
  final int maxYear;
  final YearSliderLabels labels;

  /// Wider thumb (28 px) on the phone.
  final bool phone;
  final FocusNode? focusNode;

  /// Track + thumb area plus the label row.
  static const double height =
      AppSizes.dockSliderThumbHeight + AppSizes.dockSliderLabelRow;

  @override
  State<DockYearSlider> createState() => _DockYearSliderState();
}

class _DockYearSliderState extends State<DockYearSlider> {
  FocusNode? _ownFocus;
  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());
  bool _focused = false;

  double get _thumbWidth => widget.phone
      ? AppSizes.dockSliderThumbWidthPhone
      : AppSizes.dockSliderThumbWidth;

  YearScale get _scale => YearScale(widget.maxYear);

  @override
  void initState() {
    super.initState();
    InputModality.attach();
  }

  @override
  void dispose() {
    InputModality.detach();
    _ownFocus?.dispose();
    super.dispose();
  }

  void _step(int delta) {
    final next = _scale.stepYear(widget.year, delta);
    if (next != widget.year) widget.onChanged(next);
  }

  void _setFromDx(double dx, double width) {
    final inset = _thumbWidth / 2;
    final track = (width - 2 * inset).clamp(1.0, double.infinity);
    final t = ((dx - inset) / track).clamp(0.0, 1.0);
    final year = _scale.positionToYear(t * YearScale.maxPosition);
    if (year != widget.year) widget.onChanged(year);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final int? delta = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowLeft || LogicalKeyboardKey.arrowDown => -1,
      LogicalKeyboardKey.arrowRight || LogicalKeyboardKey.arrowUp => 1,
      LogicalKeyboardKey.pageDown => -10,
      LogicalKeyboardKey.pageUp => 10,
      _ => null,
    };
    if (delta == null) return KeyEventResult.ignored;
    _step(delta);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.labels;
    final scale = _scale;
    final year = scale.clampYear(widget.year);
    final fraction = scale.yearToPosition(year) / YearScale.maxPosition;
    return Semantics(
      container: true,
      slider: true,
      label: l.semanticLabel,
      hint: l.sliderHint,
      value: l.format(year),
      increasedValue: l.format(scale.stepYear(year, 1)),
      decreasedValue: l.format(scale.stepYear(year, -1)),
      onIncrease: () => _step(1),
      onDecrease: () => _step(-1),
      child: ExcludeSemantics(
        child: Focus(
          focusNode: _focus,
          onKeyEvent: _onKey,
          onFocusChange: (f) => setState(() => _focused = f),
          child: LayoutBuilder(
            builder: (context, c) {
              final width = c.maxWidth;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  GestureDetector(
                    key: const ValueKey('dock-year-slider-track'),
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (d) {
                      _focus.requestFocus();
                      _setFromDx(d.localPosition.dx, width);
                    },
                    onHorizontalDragStart: (d) {
                      _focus.requestFocus();
                      _setFromDx(d.localPosition.dx, width);
                    },
                    onHorizontalDragUpdate: (d) =>
                        _setFromDx(d.localPosition.dx, width),
                    child: ValueListenableBuilder<bool>(
                      valueListenable: InputModality.keyboardActive,
                      builder: (context, keyboard, _) => CustomPaint(
                        key: const ValueKey('dock-year-slider-paint'),
                        size: Size(width, AppSizes.dockSliderThumbHeight),
                        painter: DockSliderTrackPainter(
                          fraction: fraction,
                          thumbWidth: _thumbWidth,
                          focusRing: _focused && keyboard,
                        ),
                      ),
                    ),
                  ),
                  _labels(scale, l, width),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _labels(YearScale scale, YearSliderLabels l, double width) {
    final texts = [
      l.format(YearScale.minYear),
      '0',
      '${scale.breakYears[2]}',
      '${scale.breakYears[3]}',
      '${scale.maxYear}',
    ];
    final inset = _thumbWidth / 2;
    final track = width - 2 * inset;
    const style = AppTextStyles.dockScaleLabel;
    final scaler = MediaQuery.textScalerOf(context);
    // Left edge and width of each label: first left-aligned, last
    // right-aligned, the others centred on their scale point.
    final widths = [
      for (final t in texts)
        (TextPainter(
          text: TextSpan(text: t, style: style),
          textDirection: TextDirection.ltr,
          textScaler: scaler,
          maxLines: 1,
        )..layout()).width,
    ];
    final last = texts.length - 1;
    double leftOf(int i) => i == 0
        ? 0
        : i == last
        ? width - widths[i]
        : inset + track * YearScale.breakPositions[i] / 1000 - widths[i] / 2;
    // A narrow slider drops the middle labels that would touch a neighbour
    // (the ruler's major ticks still mark the points).
    final shown = <int>[0];
    for (var i = 1; i < last; i++) {
      final prev = shown.last;
      final clearsPrev =
          leftOf(i) >= leftOf(prev) + widths[prev] + AppSpacing.s6;
      final clearsLast = leftOf(i) + widths[i] + AppSpacing.s6 <= leftOf(last);
      if (clearsPrev && clearsLast) shown.add(i);
    }
    shown.add(last);
    return SizedBox(
      height: AppSizes.dockSliderLabelRow,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final i in shown)
            Positioned(
              left: leftOf(i),
              top: 0,
              child: Text(texts[i], style: style, maxLines: 1),
            ),
        ],
      ),
    );
  }
}

/// Ruler fractions: majors at the scale breaks, minors per segment.
List<(double, bool)> dockRulerTicks() {
  final ticks = <(double, bool)>[];
  void segment(double from, double to, double step) {
    for (var t = from; t < to - 1e-9; t += step) {
      ticks.add((t, false));
    }
  }

  segment(0, 0.20, 0.05);
  segment(0.20, 0.45, 0.05);
  segment(0.45, 0.70, 0.0625);
  segment(0.70, 1.0, 0.05);
  final majors = [for (final p in YearScale.breakPositions) p / 1000];
  return [
    for (final t in ticks)
      if (!majors.any((m) => (m - t.$1).abs() < 1e-6)) t,
    for (final m in majors) (m, true),
  ];
}

/// Track, ruler, thumb and (only while [focusRing]) the focus ring.
class DockSliderTrackPainter extends CustomPainter {
  DockSliderTrackPainter({
    required this.fraction,
    required this.thumbWidth,
    required this.focusRing,
  });

  final double fraction;
  final double thumbWidth;
  final bool focusRing;

  @override
  void paint(Canvas canvas, Size size) {
    final inset = thumbWidth / 2;
    final track = size.width - 2 * inset;
    final cy = size.height / 2;
    final trackRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        inset,
        cy - AppSizes.dockSliderTrack / 2,
        track,
        AppSizes.dockSliderTrack,
      ),
      const Radius.circular(AppRadius.pill),
    );
    canvas.drawRRect(trackRect, Paint()..color = AppColors.track);

    final tick = Paint()
      ..color = AppColors.onDockMuted
      ..strokeWidth = AppSizes.dockSliderTickWidth;
    final tickTop = cy + AppSizes.dockSliderTrack / 2 + 2;
    for (final (t, major) in dockRulerTicks()) {
      final x = inset + track * t;
      final len = major
          ? AppSizes.dockSliderTickMajor
          : AppSizes.dockSliderTickMinor;
      canvas.drawLine(Offset(x, tickTop), Offset(x, tickTop + len), tick);
    }

    final x = inset + track * fraction;
    final thumb = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(x, cy),
        width: thumbWidth,
        height: AppSizes.dockSliderThumbHeight,
      ),
      const Radius.circular(AppRadius.flapSmall),
    );
    canvas.drawRRect(thumb, Paint()..color = AppColors.onDock);
    canvas.drawRRect(
      thumb.deflate(AppSizes.dockSliderThumbBorder),
      Paint()..color = AppColors.accent,
    );
    if (focusRing) {
      canvas.drawRRect(
        thumb.inflate(AppSizes.focusRingGap + AppSizes.focusRingWidth / 2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = AppSizes.focusRingWidth
          ..color = AppColors.onDock,
      );
    }
  }

  @override
  bool shouldRepaint(DockSliderTrackPainter old) =>
      old.fraction != fraction ||
      old.thumbWidth != thumbWidth ||
      old.focusRing != focusRing;
}
