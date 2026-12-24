import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_sizes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/fade_slide_in.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/dock_year_slider.dart';
import '../../../core/widgets/flap_number.dart';
import '../../../core/widgets/phone_action_row.dart';
import '../../../core/widgets/phone_tabs.dart';
import '../../../core/widgets/year_slider_card.dart';
import '../../../core/year/year_scale.dart';
import 'phone_metrics.dart';

/// Phone guess screen (A12.2, `PastPinTelefon`): white top row, the photo
/// (~34 % of the window), then the navy body with the "When?" / "Where?"
/// tabs, the tab's content and the fixed action row. The page never scrolls;
/// on a very low window only the tab content scrolls. [landscape] (phone held
/// sideways) puts the photo on the left and the body in a column on the right.
///
/// The map is ONE widget ([mapBox], the screen's single instance): both tabs
/// stay in the tree and the inactive one is [Offstage], so switching tabs
/// never rebuilds the platform view.
class MobileGuessView extends StatefulWidget {
  const MobileGuessView({
    super.key,
    required this.topBar,
    required this.photo,
    this.fastYearFlaps = false,
    this.entering = false,
    required this.mapBox,
    required this.year,
    required this.maxYear,
    required this.onYearChanged,
    required this.yearLabels,
    required this.yearFlapSemantic,
    required this.yearTabLabel,
    required this.yearTabValue,
    required this.placeTabLabel,
    required this.placeTabValue,
    required this.tabsSemantic,
    required this.placeText,
    required this.submitLabel,
    required this.onSubmit,
    required this.landscape,
    this.hintsLabel,
    this.onHints,
    this.hintCount = 0,
    this.actionError,
    this.initialTab = 0,
    this.tourYearKey,
    this.tourSubmitKey,
    this.tourPlaceTabKey,
  });

  final Widget topBar;

  /// The mobile [ZoomablePhoto].
  final Widget photo;

  /// The year board runs through years (A12.3 next round).
  final bool fastYearFlaps;

  /// The round came in by a slide (A12.3): the tabs and the action row fade
  /// in (never the map, a platform view).
  final bool entering;

  /// The screen's single map widget.
  final Widget mapBox;
  final int year;
  final int maxYear;
  final ValueChanged<int> onYearChanged;
  final YearSliderLabels yearLabels;

  /// Spoken label of the year leaves ("Yıl tahmini: MS 1909").
  final String Function(String year) yearFlapSemantic;
  final String yearTabLabel;
  final String yearTabValue;
  final String placeTabLabel;
  final String placeTabValue;
  final String tabsSemantic;

  /// Text under the map: the place near the pin, or how to drop one.
  final String placeText;
  final String submitLabel;

  /// null = disabled (no pin yet, or submitting).
  final VoidCallback? onSubmit;
  final bool landscape;
  final String? hintsLabel;
  final VoidCallback? onHints;
  final int hintCount;

  /// Inline error text of the last action.
  final String? actionError;
  final int initialTab;

  /// Targets of the first-game tour (A11.0b); null = not tracked.
  final GlobalKey? tourYearKey;
  final GlobalKey? tourSubmitKey;
  final GlobalKey? tourPlaceTabKey;

  @override
  State<MobileGuessView> createState() => _MobileGuessViewState();
}

class _MobileGuessViewState extends State<MobileGuessView> {
  late int _tab = widget.initialTab;

  void _select(int tab) {
    if (tab != _tab) setState(() => _tab = tab);
  }

  Widget _tabs() => PhoneTabs(
    semanticLabel: widget.tabsSemantic,
    selected: _tab,
    onChanged: _select,
    labels: [widget.yearTabLabel, widget.placeTabLabel],
    semanticValues: [widget.yearTabValue, widget.placeTabValue],
    tabKeys: [null, widget.tourPlaceTabKey],
  );

  Widget _when(PhoneGuessMetrics m) {
    final l = widget.yearLabels;
    final scale = YearScale(widget.maxYear);
    final y = scale.clampYear(widget.year);
    final shown = displayYear(y);
    final gap = m.groupGap;

    Widget step(String text, String semantic, int delta) {
      final next = scale.stepYear(y, delta);
      return Expanded(
        child: AppButton(
          label: text,
          semanticLabel: semantic,
          variant: AppButtonVariant.dock,
          size: AppButtonSize.stepPhone,
          fullWidth: true,
          onPressed: next == y ? null : () => widget.onYearChanged(next),
        ),
      );
    }

    final group = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            SizedBox(
              width: AppSizes.phoneEraWidth,
              child: Text(
                shown.era == YearEra.bc ? l.bc : l.ad,
                key: const ValueKey('phone-era'),
                style: AppTextStyles.phoneEra,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.visible,
              ),
            ),
            const SizedBox(width: AppSpacing.s10),
            Expanded(
              child: FlapNumber(
                key: const ValueKey('phone-year-flaps'),
                text: '${shown.number}',
                minSlots: 4,
                size: m.yearFlaps,
                semanticLabel: widget.yearFlapSemantic(l.format(y)),
                turnDuration: widget.fastYearFlaps
                    ? AppMotion.flapTurnFast
                    : AppMotion.flapTurn,
              ),
            ),
          ],
        ),
        SizedBox(height: gap),
        DockYearSlider(
          year: y,
          maxYear: widget.maxYear,
          onChanged: widget.onYearChanged,
          labels: l,
          phone: true,
        ),
        SizedBox(height: gap),
        Row(
          children: [
            step('−10', l.back10, -10),
            const SizedBox(width: AppSpacing.s8),
            step('−1', l.back1, -1),
            const SizedBox(width: AppSpacing.s8),
            step('+1', l.forward1, 1),
            const SizedBox(width: AppSpacing.s8),
            step('+10', l.forward10, 10),
          ],
        ),
      ],
    );
    final key = widget.tourYearKey;
    return key == null ? group : KeyedSubtree(key: key, child: group);
  }

  Widget _where() {
    return Container(
      key: const ValueKey('phone-map-card'),
      padding: const EdgeInsets.all(AppSizes.phoneMapCardPadding),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: widget.mapBox),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.s6,
              AppSpacing.s8,
              AppSpacing.s6,
              AppSpacing.s4,
            ),
            child: Text(
              widget.placeText,
              key: const ValueKey('phone-place'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.phonePlace,
            ),
          ),
        ],
      ),
    );
  }

  Widget _content(PhoneGuessMetrics m) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: _tab != 0,
          child: SingleChildScrollView(child: _when(m)),
        ),
        Offstage(offstage: _tab != 1, child: _where()),
      ],
    );
  }

  Widget _error(double side) => widget.actionError == null
      ? const SizedBox.shrink()
      : Container(
          width: double.infinity,
          margin: EdgeInsets.fromLTRB(side, AppSpacing.s8, side, 0),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s10,
            vertical: AppSpacing.s6,
          ),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.small),
          ),
          child: Semantics(
            liveRegion: true,
            child: Text(
              widget.actionError!,
              key: const ValueKey('action-error'),
              style: AppTextStyles.caption.copyWith(color: AppColors.danger),
            ),
          ),
        );

  Widget _enter(Widget child) =>
      FadeSlideIn(enabled: widget.entering, child: child);

  Widget _actions(
    PhoneGuessMetrics m, {
    double side = AppSizes.phoneSideInset,
  }) {
    return _enter(_actionRow(m, side: side));
  }

  Widget _actionRow(PhoneGuessMetrics m, {required double side}) {
    return PhoneActionRow(
      primaryLabel: widget.submitLabel,
      onPrimary: widget.onSubmit,
      primaryTargetKey: widget.tourSubmitKey,
      asideLabel: widget.hintsLabel,
      onAside: widget.onHints,
      asideCount: widget.hintCount,
      bottomPadding: m.actionBottom,
      topPadding: widget.landscape ? AppSpacing.s8 : AppSizes.phoneActionTop,
      horizontalPadding: side,
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final m = PhoneGuessMetrics.of(size, landscape: widget.landscape);
    return widget.landscape ? _landscape(context, m) : _portrait(m);
  }

  Widget _portrait(PhoneGuessMetrics m) {
    const side = AppSizes.phoneSideInset;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        widget.topBar,
        SizedBox(height: m.photoHeight, child: widget.photo),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSizes.mobileContentMaxWidth,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(side, m.tabsTop, side, 0),
                    child: _enter(_tabs()),
                  ),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        side,
                        _tab == 0 ? m.contentTop : m.tabsTop,
                        side,
                        0,
                      ),
                      child: _content(m),
                    ),
                  ),
                  _error(side),
                  _actions(m),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _landscape(BuildContext context, PhoneGuessMetrics m) {
    final size = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    final sideWidth = (size.width * 0.45).clamp(
      280.0,
      AppSizes.mobileLandscapeSidebar,
    );
    const side = AppSpacing.s12;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        widget.topBar,
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(left: pad.left, right: pad.right),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: widget.photo),
                SizedBox(
                  width: sideWidth.toDouble(),
                  child: MediaQuery.removePadding(
                    context: context,
                    removeLeft: true,
                    removeRight: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            side,
                            m.tabsTop,
                            side,
                            0,
                          ),
                          child: _enter(_tabs()),
                        ),
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              side,
                              AppSpacing.s8,
                              side,
                              0,
                            ),
                            child: _content(m),
                          ),
                        ),
                        _error(side),
                        _actions(m, side: side),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
