import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_sizes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/mobile_action_bar.dart';
import '../../../core/widgets/mobile_tab_switch.dart';
import '../../../core/widgets/mobile_top_bar.dart';
import '../../../core/widgets/year_slider_card.dart';

/// Photo height of the mobile guess screen: ~30 % of the window (250 px on a
/// 390x844 phone), never above the 3:2 height of the column and never below
/// 150 px.
double mobilePhotoHeight({
  required double windowHeight,
  required double columnWidth,
  double share = AppSizes.mobilePhotoHeightShare,
}) {
  final top = columnWidth / 1.5;
  final low = AppSizes.mobilePhotoMinHeight;
  return (windowHeight * share).clamp(low, top < low ? low : top).toDouble();
}

/// Mobile guess screen (A9.1a, design 9): top bar, photo, the "When?" /
/// "Where?" tabs, the tab's content and the fixed action row. The page never
/// scrolls; on a very low window only the tab content scrolls. [landscape]
/// (phone held sideways) puts the photo on the left and everything else in a
/// column on the right.
///
/// The map is ONE widget ([mapBox], the screen's single instance): both tabs
/// stay in the tree and the inactive one is [Offstage], so switching tabs
/// never rebuilds the platform view.
class MobileGuessView extends StatefulWidget {
  const MobileGuessView({
    super.key,
    required this.topBar,
    required this.photo,
    required this.mapBox,
    required this.year,
    required this.maxYear,
    required this.onYearChanged,
    required this.yearLabels,
    required this.yearTabLabel,
    required this.yearTabValue,
    required this.placeTabLabel,
    required this.placeTabValue,
    required this.tabsSemantic,
    required this.mapHint,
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
  });

  final MobileTopBar topBar;

  /// The mobile [ZoomablePhoto].
  final Widget photo;

  /// The screen's single map widget.
  final Widget mapBox;
  final int year;
  final int maxYear;
  final ValueChanged<int> onYearChanged;
  final YearSliderLabels yearLabels;
  final String yearTabLabel;
  final String yearTabValue;
  final String placeTabLabel;
  final String placeTabValue;
  final String tabsSemantic;
  final String mapHint;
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

  @override
  State<MobileGuessView> createState() => _MobileGuessViewState();
}

class _MobileGuessViewState extends State<MobileGuessView> {
  late int _tab = widget.initialTab;

  void _select(int tab) {
    if (tab != _tab) setState(() => _tab = tab);
  }

  Widget _tabs() => MobileTabSwitch(
    semanticLabel: widget.tabsSemantic,
    selected: _tab,
    onChanged: _select,
    tabs: [
      MobileTabSpec(label: widget.yearTabLabel, value: widget.yearTabValue),
      MobileTabSpec(label: widget.placeTabLabel, value: widget.placeTabValue),
    ],
  );

  Widget _content() {
    return LayoutBuilder(
      builder: (context, box) {
        // A very low area (sideways phone): the year card gets its dense look.
        final dense = box.maxHeight < 270;
        return Stack(
          fit: StackFit.expand,
          children: [
            Offstage(
              offstage: _tab != 0,
              child: SingleChildScrollView(
                child: _targeted(
                  widget.tourYearKey,
                  YearSliderCard(
                    year: widget.year,
                    maxYear: widget.maxYear,
                    onChanged: widget.onYearChanged,
                    labels: widget.yearLabels,
                    mobile: true,
                    mobileDense: dense,
                  ),
                ),
              ),
            ),
            Offstage(
              offstage: _tab != 1,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: widget.mapBox),
                  const SizedBox(height: AppSpacing.s8),
                  Text(
                    widget.mapHint,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  static Widget _targeted(GlobalKey? key, Widget child) =>
      key == null ? child : KeyedSubtree(key: key, child: child);

  Widget _error() => widget.actionError == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSizes.mobileSidePadding,
            AppSpacing.s8,
            AppSizes.mobileSidePadding,
            0,
          ),
          child: Text(
            widget.actionError!,
            key: const ValueKey('action-error'),
            style: AppTextStyles.caption.copyWith(color: AppColors.danger),
          ),
        );

  Widget _actions({double top = AppSpacing.s12}) => MobileActionBar(
    primaryLabel: widget.submitLabel,
    onPrimary: widget.onSubmit,
    primaryTargetKey: widget.tourSubmitKey,
    hintsLabel: widget.hintsLabel,
    onHints: widget.onHints,
    hintCount: widget.hintCount,
    topPadding: top,
    bottomPadding: widget.landscape ? AppSpacing.s12 : AppSpacing.s24,
  );

  @override
  Widget build(BuildContext context) {
    return widget.landscape ? _landscape(context) : _portrait(context);
  }

  Widget _portrait(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final columnWidth = size.width < AppSizes.mobileContentMaxWidth
        ? size.width
        : AppSizes.mobileContentMaxWidth;
    final photoHeight = mobilePhotoHeight(
      windowHeight: size.height,
      columnWidth: columnWidth,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        widget.topBar,
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSizes.mobileContentMaxWidth,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(height: photoHeight, child: widget.photo),
                  const SizedBox(height: AppSpacing.s12),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSizes.mobileSidePadding,
                    ),
                    child: _tabs(),
                  ),
                  const SizedBox(height: AppSpacing.s12),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSizes.mobileSidePadding,
                      ),
                      child: _content(),
                    ),
                  ),
                  _error(),
                  _actions(),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _landscape(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    final side = (size.width * 0.45).clamp(
      280.0,
      AppSizes.mobileLandscapeSidebar,
    );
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
                  width: side.toDouble(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.s12,
                          AppSpacing.s8,
                          AppSpacing.s12,
                          0,
                        ),
                        child: _tabs(),
                      ),
                      const SizedBox(height: AppSpacing.s8),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.s12,
                          ),
                          child: _content(),
                        ),
                      ),
                      _error(),
                      _actions(top: AppSpacing.s8),
                    ],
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
