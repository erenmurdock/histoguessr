import 'package:flutter/material.dart';

import '../../../core/format/score_format.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_sizes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/mobile_action_bar.dart';
import '../../../core/widgets/mobile_top_bar.dart';
import '../../../core/widgets/score_bar.dart';

/// One line of the mobile result's breakdown card: "Time · 5 years off" with
/// the points on the right and a bar under it.
class MobileBreakdownRow {
  const MobileBreakdownRow({
    required this.label,
    required this.detail,
    required this.points,
    required this.maxPoints,
    required this.barSemanticLabel,
  });

  final String label;

  /// "5 yıl fark" / "329 km"; may be empty.
  final String detail;
  final int points;
  final int maxPoints;
  final String barSemanticLabel;
}

/// Mobile round result (A9.1a, design 10): top bar, the photo with the answer
/// caption, the round score, the breakdown card, the result map (both pins
/// fitted by the map) and the action row (hints sheet, next round). On a low
/// window the middle part scrolls; sideways it becomes a second column.
class MobileResultView extends StatelessWidget {
  const MobileResultView({
    super.key,
    required this.topBar,
    required this.photo,
    required this.mapBox,
    required this.score,
    required this.scoreOutOf,
    required this.progress,
    required this.rows,
    required this.languageCode,
    required this.semanticSummary,
    required this.nextLabel,
    required this.onNext,
    required this.landscape,
    this.nextFocusNode,
    this.hintsLabel,
    this.onHints,
    this.hintCount = 0,
    this.errorText,
    this.penaltyLabel,
    this.penaltyText,
    this.story,
  });

  /// A11.2: the story card under the breakdown (null = no story). With a
  /// story the middle part always scrolls and the map keeps its fixed height.
  final Widget? story;

  /// Preview lines of the story card on a phone.
  static const int storyPreviewLines = 4;

  final MobileTopBar topBar;

  /// Mobile [ZoomablePhoto] with the answer caption.
  final Widget photo;

  /// The screen's single map widget, in result mode.
  final Widget mapBox;
  final int score;
  final String scoreOutOf;

  /// 0..1, drives the count-up and the bars (reduced motion: already 1).
  final Animation<double> progress;
  final List<MobileBreakdownRow> rows;
  final String languageCode;
  final String semanticSummary;
  final String nextLabel;
  final VoidCallback? onNext;
  final bool landscape;
  final FocusNode? nextFocusNode;
  final String? hintsLabel;
  final VoidCallback? onHints;
  final int hintCount;
  final String? errorText;

  /// "Hint" / "−1.000": shown under the bars only when hints cost points.
  final String? penaltyLabel;
  final String? penaltyText;

  static const double _scoreBlock = 64;
  static const double _rowBlock = 46;
  static const double _cardPadding = 28;
  static const double _gap = AppSpacing.s12;

  static const double _penaltyBlock = 30;

  double get _cardHeight =>
      _cardPadding +
      rows.length * _rowBlock +
      (rows.length - 1) * _gap +
      (penaltyText == null ? 0 : _penaltyBlock);

  Widget _score() {
    return AnimatedBuilder(
      animation: progress,
      builder: (context, _) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(
            formatScore((score * progress.value).round(), languageCode),
            key: const ValueKey('mobile-round-score'),
            style: AppTextStyles.scoreMobile,
          ),
          const SizedBox(width: AppSpacing.s8),
          Text(
            scoreOutOf,
            style: AppTextStyles.body.copyWith(color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _card() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          width: AppSizes.borderWidth,
          color: AppColors.border,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const SizedBox(height: _gap),
            _row(rows[i]),
          ],
          if (penaltyText != null) ...[
            const SizedBox(height: AppSpacing.s10),
            Row(
              key: const ValueKey('mobile-hint-penalty'),
              children: [
                Expanded(
                  child: Text(
                    penaltyLabel ?? '',
                    style: AppTextStyles.labelSmall.copyWith(
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
                Text(
                  penaltyText!,
                  style: AppTextStyles.labelSmall.copyWith(
                    color: AppColors.danger,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _row(MobileBreakdownRow r) {
    return AnimatedBuilder(
      animation: progress,
      builder: (context, _) {
        final shown = (r.points * progress.value).round();
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Flexible(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: r.label,
                          style: AppTextStyles.label.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (r.detail.isNotEmpty)
                          TextSpan(
                            text: ' · ${r.detail}',
                            style: AppTextStyles.label.copyWith(
                              fontWeight: FontWeight.w500,
                              color: AppColors.textMuted,
                            ),
                          ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                Text(
                  formatScore(shown, languageCode),
                  style: AppTextStyles.label.copyWith(
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s8),
            ScoreBar(
              value: shown,
              max: r.maxPoints,
              semanticLabel: r.barSemanticLabel,
            ),
          ],
        );
      },
    );
  }

  Widget _error() => errorText == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSizes.mobileSidePadding,
            AppSpacing.s8,
            AppSizes.mobileSidePadding,
            0,
          ),
          child: Text(
            errorText!,
            key: const ValueKey('action-error'),
            style: AppTextStyles.caption.copyWith(color: AppColors.danger),
          ),
        );

  Widget _actions({double top = 0, double bottom = AppSpacing.s24}) =>
      MobileActionBar(
        primaryLabel: nextLabel,
        onPrimary: onNext,
        primaryFocusNode: nextFocusNode,
        hintsLabel: hintsLabel,
        onHints: onHints,
        hintCount: hintCount,
        topPadding: top,
        bottomPadding: bottom,
      );

  @override
  Widget build(BuildContext context) =>
      landscape ? _landscape(context) : _portrait(context);

  Widget _portrait(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final columnWidth = size.width < AppSizes.mobileContentMaxWidth
        ? size.width
        : AppSizes.mobileContentMaxWidth;
    final photoHeight = mobilePhotoHeight(
      windowHeight: size.height,
      columnWidth: columnWidth,
      share: AppSizes.mobileResultPhotoShare,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        topBar,
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSizes.mobileContentMaxWidth,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(height: photoHeight, child: photo),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSizes.mobileSidePadding),
                      child: _middle(),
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

  /// Score, breakdown and the map. The map takes what is left; when that is
  /// less than [AppSizes.mobileResultMapMinHeight] the block scrolls and the
  /// map keeps a fixed height instead.
  Widget _middle() {
    return LayoutBuilder(
      builder: (context, box) {
        final fixed = _scoreBlock + _gap + _cardHeight + _gap;
        final room = box.maxHeight - fixed;
        final scroll =
            room < AppSizes.mobileResultMapMinHeight || story != null;
        final children = <Widget>[
          _score(),
          const SizedBox(height: _gap),
          _card(),
          const SizedBox(height: _gap),
          if (story != null) ...[story!, const SizedBox(height: _gap)],
        ];
        return Semantics(
          container: true,
          explicitChildNodes: true,
          label: semanticSummary,
          child: scroll
              ? SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ...children,
                      SizedBox(
                        height: AppSizes.mobileResultMapMinHeight + 50,
                        child: mapBox,
                      ),
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ...children,
                    Expanded(child: mapBox),
                  ],
                ),
        );
      },
    );
  }

  Widget _landscape(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    final side = (size.width * 0.5).clamp(300.0, 420.0).toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        topBar,
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(left: pad.left, right: pad.right),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: photo),
                SizedBox(
                  width: side,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: Semantics(
                          container: true,
                          explicitChildNodes: true,
                          label: semanticSummary,
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(AppSpacing.s12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _score(),
                                const SizedBox(height: _gap),
                                _card(),
                                const SizedBox(height: _gap),
                                if (story != null) ...[
                                  story!,
                                  const SizedBox(height: _gap),
                                ],
                                SizedBox(
                                  height:
                                      AppSizes.mobileResultMapMinHeight + 30,
                                  child: mapBox,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      _error(),
                      _actions(top: AppSpacing.s8, bottom: AppSpacing.s12),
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

/// Photo height of the mobile result screen (A9.1a): a share of the window,
/// never above the 3:2 height of the column and never below 150 px.
double mobilePhotoHeight({
  required double windowHeight,
  required double columnWidth,
  double share = AppSizes.mobilePhotoHeightShare,
}) {
  final top = columnWidth / 1.5;
  final low = AppSizes.mobilePhotoMinHeight;
  return (windowHeight * share).clamp(low, top < low ? low : top).toDouble();
}
