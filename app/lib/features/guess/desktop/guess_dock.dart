import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_sizes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/dock_year_slider.dart';
import '../../../core/widgets/flap_number.dart';
import '../../../core/widgets/year_slider_card.dart';
import '../../../core/year/year_scale.dart';
import 'desktop_metrics.dart';

/// Texts of [GuessDock] that [YearSliderLabels] does not carry.
class GuessDockLabels {
  const GuessDockLabels({
    required this.year,
    required this.yearFlapSemantic,
    required this.hintCost,
    required this.hintAction,
    required this.submit,
  });

  final YearSliderLabels year;
  final String Function(String year) yearFlapSemantic;

  /// "−500" on the hint button.
  final String hintCost;

  /// Spoken name of the hint button ("İpucu aç, 500 puan").
  final String hintAction;
  final String submit;
}

/// Navy bottom bar of the desktop guess screen (A12.2): era + year flaps,
/// "Ne zaman?" with -10 / -1 / +1 / +10 and the year slider, the hint
/// button and "Tahmin et".
class GuessDock extends StatelessWidget {
  const GuessDock({
    super.key,
    required this.metrics,
    required this.year,
    required this.maxYear,
    required this.onYearChanged,
    required this.labels,
    required this.showHint,
    required this.onHint,
    required this.onSubmit,
    this.yearKey,
    this.submitKey,
  });

  final DesktopGuessMetrics metrics;
  final int year;
  final int maxYear;
  final ValueChanged<int> onYearChanged;
  final GuessDockLabels labels;

  /// false: no hint button (the Daily, no hints in this image).
  final bool showHint;

  /// null = disabled.
  final VoidCallback? onHint;
  final VoidCallback? onSubmit;

  /// Tour targets (A11.0b): the year group and the submit button.
  final GlobalKey? yearKey;
  final GlobalKey? submitKey;

  @override
  Widget build(BuildContext context) {
    final l = labels.year;
    final scale = YearScale(maxYear);
    final y = scale.clampYear(year);
    final shown = displayYear(y);
    final era = shown.era == YearEra.bc ? l.bc : l.ad;
    final m = metrics;
    final gap = SizedBox(width: m.dockGap);

    final flaps = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: AppSizes.dockEraWidth,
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
        FlapNumber(
          key: const ValueKey('dock-year-flaps'),
          text: '${shown.number}',
          minSlots: 4,
          size: m.yearFlaps,
          semanticLabel: labels.yearFlapSemantic(l.format(y)),
        ),
      ],
    );

    Widget step(String text, String semantic, int delta) {
      final next = scale.stepYear(y, delta);
      return Padding(
        padding: const EdgeInsets.only(left: AppSpacing.s6),
        child: SizedBox(
          width: m.stepMinWidth,
          child: AppButton(
            label: text,
            semanticLabel: semantic,
            variant: AppButtonVariant.dock,
            size: AppButtonSize.step,
            fullWidth: true,
            onPressed: next == y ? null : () => onYearChanged(next),
          ),
        ),
      );
    }

    final steps = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        step('−10', l.back10, -10),
        step('−1', l.back1, -1),
        step('+1', l.forward1, 1),
        step('+10', l.forward10, 10),
      ],
    );

    final middle = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, c) {
            // The title goes when the steps need its room (it stays in the
            // slider's Semantics label).
            final stepsWidth = 4 * (m.stepMinWidth + AppSpacing.s6);
            final showTitle = c.maxWidth >= stepsWidth + 120;
            return Row(
              children: [
                if (showTitle)
                  Expanded(
                    child: ExcludeSemantics(
                      child: Text(
                        l.title,
                        style: AppTextStyles.dockTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                else
                  const Spacer(),
                steps,
              ],
            );
          },
        ),
        SizedBox(height: m.short ? AppSpacing.s4 : AppSpacing.s10),
        DockYearSlider(
          year: y,
          maxYear: maxYear,
          labels: l,
          onChanged: onYearChanged,
        ),
      ],
    );

    final yearGroup = Row(
      children: [
        flaps,
        gap,
        Expanded(child: middle),
      ],
    );

    return Container(
      key: const ValueKey('guess-dock'),
      height: m.dockHeight,
      color: AppColors.dock,
      padding: const EdgeInsets.symmetric(horizontal: AppSizes.overlayInsetX),
      child: Row(
        children: [
          Expanded(
            child: yearKey == null
                ? yearGroup
                : KeyedSubtree(key: yearKey, child: yearGroup),
          ),
          gap,
          if (showHint) ...[
            SizedBox(
              width: m.hintIconOnly
                  ? AppSizes.dockActionHeight
                  : AppSizes.dockHintWidth,
              child: AppButton(
                key: const ValueKey('dock-hint'),
                label: m.hintIconOnly ? '' : labels.hintCost,
                semanticLabel: labels.hintAction,
                variant: AppButtonVariant.surface,
                size: AppButtonSize.heroAside,
                fullWidth: true,
                leadingIcon: LucideIcons.lightbulb,
                onPressed: onHint,
              ),
            ),
            const SizedBox(width: AppSpacing.s12),
          ],
          SizedBox(
            width: m.submitWidth,
            child: KeyedSubtree(
              key: submitKey,
              child: AppButton(
                key: const ValueKey('dock-submit'),
                label: labels.submit,
                size: AppButtonSize.hero,
                fullWidth: true,
                onPressed: onSubmit,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
