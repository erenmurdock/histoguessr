import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_sizes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/fade_slide_in.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/dock_year_slider.dart';
import '../../../core/widgets/flap_number.dart';
import '../../../core/widgets/phone_action_row.dart';
import '../../../core/widgets/phone_tabs.dart';
import '../../../core/widgets/year_slider_card.dart';
import '../../../core/year/year_scale.dart';
import 'phone_metrics.dart';

/// Phone guess screen (A12.4b, design 07): white top row, then the photo in
/// ALL the height the controls leave, then the navy panel with the "When?" /
/// "Where?" tabs, the tab's content (the same height for both) and the
/// action row. The page never scrolls. [landscape] (phone held sideways)
/// puts the photo on the left and the panel in a column on the right. With
/// [mapExpanded] the same map fills everything under the top row (the time
/// stays in sight).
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
    this.mapExpanded = false,
    this.openMapLabel = '',
    this.closeMapLabel = '',
    this.onOpenMap,
    this.onCloseMap,
    this.mapDoneLabel,
    this.openMapFocus,
  });

  /// The map fills the screen (A12.4b).
  final bool mapExpanded;
  final String openMapLabel;
  final String closeMapLabel;
  final VoidCallback? onOpenMap;

  /// The shrink button or Esc.
  final VoidCallback? onCloseMap;

  /// "Tamam" under the full-screen map (A12.4d): shrinks it like the shrink
  /// button, never submits. null = no pin yet, no button.
  final String? mapDoneLabel;
  final FocusNode? openMapFocus;

  final Widget topBar;

  /// The draggable photo ([PhonePhoto]).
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
    final group = PhoneYearPanel(
      metrics: m,
      year: widget.year,
      maxYear: widget.maxYear,
      onChanged: widget.onYearChanged,
      labels: widget.yearLabels,
      flapSemantic: widget.yearFlapSemantic,
      fastFlaps: widget.fastYearFlaps,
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
      child: widget.mapExpanded
          ? const SizedBox.expand()
          : _mapWithFooter(expanded: false),
    );
  }

  Widget _mapWithFooter({required bool expanded}) {
    final bottom = expanded ? MediaQuery.paddingOf(context).bottom : 0.0;
    final done = widget.mapDoneLabel;
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.mapBox,
        Positioned(
          left: AppSpacing.s8,
          right: AppSpacing.s8,
          bottom: AppSpacing.s8 + bottom,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PhoneMapFooter(
                placeText: widget.placeText,
                expanded: expanded,
                buttonLabel: expanded
                    ? widget.closeMapLabel
                    : widget.openMapLabel,
                focusNode: expanded ? null : widget.openMapFocus,
                onPressed: expanded ? widget.onCloseMap : widget.onOpenMap,
              ),
              if (expanded && done != null) ...[
                const SizedBox(height: AppSpacing.s8),
                PointerInterceptor(
                  child: AppButton(
                    key: const ValueKey('phone-map-done'),
                    label: done,
                    size: AppButtonSize.heroPhone,
                    fullWidth: true,
                    onPressed: widget.onCloseMap,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// The full-screen map under the top row; Esc shrinks it.
  Widget _expandedMap() => Focus(
    key: const ValueKey('phone-map-full'),
    autofocus: true,
    onKeyEvent: (node, event) {
      if (event is KeyDownEvent &&
          event.logicalKey == LogicalKeyboardKey.escape) {
        widget.onCloseMap?.call();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    },
    child: ColoredBox(
      color: AppColors.surface,
      child: _mapWithFooter(expanded: true),
    ),
  );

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
      bottomPadding: widget.landscape
          ? AppSizes.phoneActionTop
          : AppSizes.phoneActionBottom,
      topPadding: widget.landscape ? AppSpacing.s8 : AppSizes.phoneActionTop,
      horizontalPadding: side,
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final m = PhoneGuessMetrics.of(size, landscape: widget.landscape);
    final open = widget.mapExpanded;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        widget.topBar,
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              ExcludeSemantics(
                excluding: open,
                child: ExcludeFocus(
                  excluding: open,
                  child: widget.landscape
                      ? _landscape(context, m)
                      : _portrait(m),
                ),
              ),
              if (open) _expandedMap(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _portrait(PhoneGuessMetrics m) {
    const side = AppSizes.phoneSideInset;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: widget.photo),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSizes.mobileContentMaxWidth,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    side,
                    AppSizes.phoneTabsTop,
                    side,
                    AppSizes.phoneTabsTop,
                  ),
                  child: _enter(_tabs()),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: side),
                  child: SizedBox(height: m.contentHeight, child: _content(m)),
                ),
                _error(side),
                _actions(m),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _landscape(BuildContext context, PhoneGuessMetrics m) {
    final size = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    const side = AppSpacing.s12;
    return Padding(
      padding: EdgeInsets.only(left: pad.left, right: pad.right),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: widget.photo),
          SizedBox(
            width: PhoneResultMetrics.landscapeSide(size),
            child: MediaQuery.removePadding(
              context: context,
              removeLeft: true,
              removeRight: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      side,
                      AppSizes.phoneTabsTopLandscape,
                      side,
                      AppSpacing.s8,
                    ),
                    child: _enter(_tabs()),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: side),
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
    );
  }
}

/// The phone's "When?" controls (A12.4b): era and year leaves, the slider and
/// the four steps. Also in friends' rooms (A13.6).
class PhoneYearPanel extends StatelessWidget {
  const PhoneYearPanel({
    super.key,
    required this.metrics,
    required this.year,
    required this.maxYear,
    required this.onChanged,
    required this.labels,
    required this.flapSemantic,
    this.fastFlaps = false,
  });

  final PhoneGuessMetrics metrics;
  final int year;
  final int maxYear;
  final ValueChanged<int> onChanged;
  final YearSliderLabels labels;
  final String Function(String year) flapSemantic;
  final bool fastFlaps;

  @override
  Widget build(BuildContext context) {
    final l = labels;
    final scale = YearScale(maxYear);
    final y = scale.clampYear(year);
    final shown = displayYear(y);

    Widget step(String text, String semantic, int delta) {
      final next = scale.stepYear(y, delta);
      return Expanded(
        child: AppButton(
          label: text,
          semanticLabel: semantic,
          variant: AppButtonVariant.dock,
          size: AppButtonSize.stepPhone,
          height: metrics.stepHeight,
          fullWidth: true,
          onPressed: next == y ? null : () => onChanged(next),
        ),
      );
    }

    return Column(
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
                size: FlapSize.phoneCompact,
                leafHeight: metrics.yearFlap,
                semanticLabel: flapSemantic(l.format(y)),
                turnDuration: fastFlaps
                    ? AppMotion.flapTurnFast
                    : AppMotion.flapTurn,
              ),
            ),
          ],
        ),
        SizedBox(height: metrics.gapAboveSlider),
        DockYearSlider(
          year: y,
          maxYear: maxYear,
          onChanged: onChanged,
          labels: l,
          phone: true,
        ),
        SizedBox(height: metrics.gapBelowSlider),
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
  }
}

/// Bottom row over the phone's map (A12.4b): the place near the pin (or how
/// to drop one) on a white label, and the full-screen / shrink button.
class PhoneMapFooter extends StatelessWidget {
  const PhoneMapFooter({
    super.key,
    required this.placeText,
    required this.expanded,
    required this.buttonLabel,
    required this.onPressed,
    this.focusNode,
  });

  final String placeText;
  final bool expanded;
  final String buttonLabel;
  final VoidCallback? onPressed;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Expanded(
        child: IgnorePointer(
          child: Align(
            alignment: Alignment.bottomLeft,
            heightFactor: 1,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s10,
                vertical: AppSpacing.s4,
              ),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.small),
              ),
              child: Text(
                placeText,
                key: const ValueKey('phone-place'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.phonePlace,
              ),
            ),
          ),
        ),
      ),
      if (onPressed != null) ...[
        const SizedBox(width: AppSpacing.s8),
        PointerInterceptor(
          child: AppIconButton(
            key: ValueKey(expanded ? 'phone-map-shrink' : 'phone-map-open'),
            icon: expanded ? LucideIcons.minimize : LucideIcons.maximize,
            semanticLabel: buttonLabel,
            variant: AppIconButtonVariant.surface,
            focusNode: focusNode,
            onPressed: onPressed,
          ),
        ),
      ],
    ],
  );
}
