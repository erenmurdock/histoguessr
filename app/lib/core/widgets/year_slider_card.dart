import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import '../theme/app_opacity.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../theme/card_density.dart';
import '../year/year_scale.dart';
import 'app_button.dart';
import 'app_card.dart';
import 'input_modality.dart';
import 'interactive_surface.dart';

/// Already-localized texts of [YearSliderCard].
class YearSliderLabels {
  const YearSliderLabels({
    required this.title,
    required this.maxPoints,
    required this.sliderHint,
    required this.semanticLabel,
    required this.bc,
    required this.ad,
    required this.back10,
    required this.back1,
    required this.forward1,
    required this.forward10,
  });

  final String title;
  final String maxPoints;
  final String sliderHint;
  final String semanticLabel;
  final String bc;
  final String ad;
  final String back10;
  final String back1;
  final String forward1;
  final String forward10;

  String format(int year) => formatYearWithEra(year, bcLabel: bc, adLabel: ad);
}

/// "When?" card: big year readout, non-linear slider, scale labels and
/// -10 / -1 / +1 / +10 buttons. Controlled: [year] and [onChanged] come from
/// the parent; [maxYear] is the upper bound (current year, injectable).
class YearSliderCard extends StatefulWidget {
  const YearSliderCard({
    super.key,
    required this.year,
    required this.onChanged,
    required this.maxYear,
    required this.labels,
    this.compact = false,
    this.density = CardDensity.normal,
    this.showSteps = true,
    this.mobile = false,
    this.mobileDense = false,
  });

  final int year;
  final ValueChanged<int> onChanged;
  final int maxYear;
  final YearSliderLabels labels;

  /// Short windows: leaves out the slider hint line.
  final bool compact;

  /// Short windows (A5.4): see [CardDensity]. [CardDensity.compact] and up
  /// also hide the slider hint; tight = less spacing; tiny = small year
  /// digits and 40 px step buttons.
  final CardDensity density;

  /// false = the -10/-1/+1/+10 row is left out (the lowest windows while
  /// hints are open); the slider and the arrow keys still work.
  final bool showSteps;

  /// Mobile "When?" tab (A9.1a, design 9): no title row, 52 px year digits,
  /// a "year slider" caption, 48 px step buttons, 18 px padding.
  final bool mobile;

  /// Mobile on a very low window (sideways phone): smaller digits, 44 px
  /// step buttons, tighter padding.
  final bool mobileDense;

  @override
  State<YearSliderCard> createState() => _YearSliderCardState();
}

class _YearSliderCardState extends State<YearSliderCard> {
  late final FocusNode _sliderFocus = FocusNode(onKeyEvent: _onKey);
  bool _showRing = false;

  @override
  void initState() {
    super.initState();
    _sliderFocus.addListener(_updateRing);
    InputModality.attach();
    InputModality.keyboardActive.addListener(_updateRing);
  }

  // :focus-visible rule shared with InteractiveSurface (see InputModality):
  // ring only while focused AND the last input was a key press. A click
  // still moves focus here, just without the ring.
  void _updateRing() {
    final show = _sliderFocus.hasFocus && InputModality.keyboardActive.value;
    if (show != _showRing) setState(() => _showRing = show);
  }

  @override
  void dispose() {
    _sliderFocus.removeListener(_updateRing);
    InputModality.keyboardActive.removeListener(_updateRing);
    InputModality.detach();
    _sliderFocus.dispose();
    super.dispose();
  }

  static const _thumbShape = RoundSliderThumbShape();
  static const _overlayShape = RoundSliderOverlayShape();

  late final SliderThemeData _sliderTheme = SliderThemeData(
    trackHeight: AppSpacing.s4,
    activeTrackColor: AppColors.accentText,
    inactiveTrackColor: AppColors.border,
    thumbColor: AppColors.accentText,
    overlayColor: AppColors.accentText.withValues(alpha: AppOpacity.halo),
    thumbShape: _thumbShape,
    overlayShape: _overlayShape,
  );

  /// Gap between the slider's edge and the start of its track: the track is
  /// inset by the larger of the thumb and overlay radii, so the tick labels
  /// must use the same inset to sit under the matching point of the track.
  double get _trackInset {
    final thumb = _thumbShape.getPreferredSize(true, false).width / 2;
    final overlay = _overlayShape.getPreferredSize(true, false).width / 2;
    return thumb > overlay ? thumb : overlay;
  }

  YearScale get _scale => YearScale(widget.maxYear);

  void _step(int delta) {
    final next = _scale.stepYear(widget.year, delta);
    if (next != widget.year) widget.onChanged(next);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final int? delta = switch (key) {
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
    final shown = displayYear(year);
    final era = shown.era == YearEra.bc ? l.bc : l.ad;
    final atMin = year <= YearScale.minYear;
    final atMax = year >= scale.maxYear;

    final d = widget.density;
    if (widget.mobile) {
      return _mobileCard(l, scale, year, shown, era, atMin, atMax);
    }
    final gap = SizedBox(height: d.innerGap);
    return AppCard(
      padding: EdgeInsets.all(d.cardPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  l.title,
                  style: d.isTiny
                      ? AppTextStyles.title3Compact
                      : AppTextStyles.title2,
                ),
              ),
              Text(
                l.maxPoints,
                style: AppTextStyles.caption.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
          gap,
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                era,
                style: AppTextStyles.label.copyWith(
                  color: AppColors.accentText,
                ),
              ),
              const SizedBox(width: AppSpacing.s8),
              Text(
                '${shown.number}',
                style: d.isTiny
                    ? AppTextStyles.yearDisplayCompact
                    : AppTextStyles.yearDisplay,
              ),
            ],
          ),
          gap,
          if (!widget.compact && !d.hidesHints)
            Text(
              l.sliderHint,
              style: AppTextStyles.caption.copyWith(color: AppColors.textMuted),
            ),
          _slider(scale, year, l, hintHidden: widget.compact || d.hidesHints),
          _scaleLabels(scale, l),
          if (widget.showSteps) ...[
            gap,
            Row(
              children: [
                _stepButton('−10', l.back10, -10, atMin),
                const SizedBox(width: AppSpacing.s8),
                _stepButton('−1', l.back1, -1, atMin),
                const SizedBox(width: AppSpacing.s8),
                _stepButton('+1', l.forward1, 1, atMax),
                const SizedBox(width: AppSpacing.s8),
                _stepButton('+10', l.forward10, 10, atMax),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _mobileCard(
    YearSliderLabels l,
    YearScale scale,
    int year,
    DisplayYear shown,
    String era,
    bool atMin,
    bool atMax,
  ) {
    final dense = widget.mobileDense;
    final gap = SizedBox(height: dense ? AppSpacing.s8 : AppSpacing.s14);
    return AppCard(
      radius: AppRadius.card,
      padding: EdgeInsets.all(dense ? AppSpacing.s12 : 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                era,
                style: AppTextStyles.label.copyWith(
                  color: AppColors.accentText,
                ),
              ),
              const SizedBox(width: AppSpacing.s8),
              Text(
                '${shown.number}',
                style: dense
                    ? AppTextStyles.yearDisplayCompact
                    : AppTextStyles.yearDisplayMobile,
              ),
            ],
          ),
          gap,
          if (!dense)
            Text(
              l.sliderHint,
              style: AppTextStyles.caption.copyWith(color: AppColors.textMuted),
            ),
          _slider(scale, year, l, hintHidden: dense),
          _scaleLabels(scale, l),
          if (widget.showSteps) ...[
            gap,
            Row(
              children: [
                _stepButton('−10', l.back10, -10, atMin),
                const SizedBox(width: AppSpacing.s8),
                _stepButton('−1', l.back1, -1, atMin),
                const SizedBox(width: AppSpacing.s8),
                _stepButton('+1', l.forward1, 1, atMax),
                const SizedBox(width: AppSpacing.s8),
                _stepButton('+10', l.forward10, 10, atMax),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _slider(
    YearScale scale,
    int year,
    YearSliderLabels l, {
    required bool hintHidden,
  }) {
    return Semantics(
      container: true,
      slider: true,
      label: l.semanticLabel,
      // A hidden hint line stays available to screen readers.
      hint: hintHidden ? l.sliderHint : null,
      value: l.format(year),
      increasedValue: l.format(scale.stepYear(year, 1)),
      decreasedValue: l.format(scale.stepYear(year, -1)),
      onIncrease: () => _step(1),
      onDecrease: () => _step(-1),
      child: ExcludeSemantics(
        // Slider does not take focus on a pointer press by itself, so the
        // card does it: click then arrow keys work like Tab then arrow keys.
        child: Listener(
          onPointerDown: (_) => _sliderFocus.requestFocus(),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              SizedBox(
                // Phone: a 44 px touch area (the track and thumb stay the same
                // size, centred in it).
                height: widget.mobile
                    ? AppSizes.mobileTouchTarget
                    : AppSizes.yearSliderHeight,
                child: SliderTheme(
                  data: _sliderTheme,
                  child: Slider(
                    focusNode: _sliderFocus,
                    min: YearScale.minPosition,
                    max: YearScale.maxPosition,
                    value: scale.yearToPosition(year),
                    onChanged: (p) {
                      final next = scale.positionToYear(p);
                      if (next != widget.year) widget.onChanged(next);
                    },
                  ),
                ),
              ),
              if (_showRing)
                Positioned.fill(
                  key: const ValueKey('year-slider-focus-ring'),
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(
                          focusRingRadius(AppRadius.button),
                        ),
                        border: Border.all(
                          color: AppColors.accentText,
                          width: AppSizes.focusRingWidth,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _scaleLabels(YearScale scale, YearSliderLabels l) {
    final texts = [
      l.format(YearScale.minYear),
      '0',
      '${scale.breakYears[2]}',
      '${scale.breakYears[3]}',
      '${scale.maxYear}',
    ];
    final style = AppTextStyles.tiny.copyWith(color: AppColors.textMuted);
    final inset = _trackInset;
    return SizedBox(
      height: AppSizes.scaleLabelRowHeight,
      child: LayoutBuilder(
        builder: (context, c) {
          final trackWidth = c.maxWidth - 2 * inset;
          final last = texts.length - 1;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              for (var i = 0; i < texts.length; i++)
                if (i == 0)
                  Positioned(
                    left: 0,
                    top: 0,
                    child: Text(texts[i], style: style, maxLines: 1),
                  )
                else if (i == last)
                  Positioned(
                    right: 0,
                    top: 0,
                    child: Text(texts[i], style: style, maxLines: 1),
                  )
                else
                  Positioned(
                    // Centre of the label = track point of that year.
                    left:
                        inset + trackWidth * YearScale.breakPositions[i] / 1000,
                    top: 0,
                    child: FractionalTranslation(
                      translation: const Offset(-0.5, 0),
                      child: Text(texts[i], style: style, maxLines: 1),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }

  Widget _stepButton(String text, String semantic, int delta, bool disabled) {
    return Expanded(
      child: AppButton(
        label: text,
        semanticLabel: semantic,
        variant: AppButtonVariant.tonal,
        size: widget.mobile && !widget.mobileDense
            ? AppButtonSize.medium
            : AppButtonSize.small,
        dense: widget.density.isTiny,
        fullWidth: true,
        onPressed: disabled ? null : () => _step(delta),
      ),
    );
  }
}
