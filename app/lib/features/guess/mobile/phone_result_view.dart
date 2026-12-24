import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_sizes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/flap_number.dart';
import '../../../core/widgets/guess_side_panel.dart';

/// Phone round result (A12.2, `PastPinTelefonSonuc`): the top row, the photo
/// with the white answer card hanging over its bottom edge, the navy score
/// card, the map card and the fixed action row. When the window is too low
/// for the map's smallest height the middle part scrolls; the action row
/// always stays. [landscape]: the photo (with the answer card) on the left,
/// the cards and the action row in a column on the right.
///
/// [map] null ("time is up" without an answer): [extra] takes its place.
class PhoneResultView extends StatelessWidget {
  const PhoneResultView({
    super.key,
    required this.topBar,
    required this.photo,
    required this.score,
    required this.actions,
    required this.landscape,
    this.answer,
    this.map,
    this.extra,
    this.error,
    this.semanticSummary,
  });

  final Widget topBar;
  final Widget photo;

  /// White answer card over the photo's bottom-left corner.
  final Widget? answer;

  /// Navy round score card ([PhoneScoreCard]).
  final Widget score;

  /// White card holding the result map (takes the remaining height).
  final Widget? map;

  /// Card shown when there is no map ("Süre doldu").
  final Widget? extra;
  final Widget actions;
  final Widget? error;

  /// Spoken summary of the round (score, time, place).
  final String? semanticSummary;
  final bool landscape;

  /// Height of the score card, kept as a safe estimate for the
  /// fit-or-scroll decision (leaves + bar rows + paddings + a margin).
  static double scoreCardEstimate(double flap) =>
      AppSizes.phoneResultCardPadding * 2 +
      flap +
      AppSpacing.s12 +
      AppTextStyles.sideTitleSmall.fontSize! * 1.4 +
      AppSpacing.s6 +
      AppSizes.resultBarHeight +
      AppSpacing.s16;

  static double photoHeight(Size window) {
    final top = window.width * 0.75;
    final low = AppSizes.phoneResultPhotoMin;
    return (window.height * AppSizes.phoneResultPhotoShare)
        .clamp(low, top < low ? low : top)
        .toDouble();
  }

  /// Leaves of the round score: smaller on a low window.
  static double flapHeight(Size window, {required bool landscape}) => landscape
      ? AppSizes.phoneResultFlapLandscape
      : window.height < AppSizes.phoneCompactBelowHeight
      ? AppSizes.phoneResultFlapCompact
      : AppSizes.phoneResultFlap;

  @override
  Widget build(BuildContext context) {
    final window = MediaQuery.sizeOf(context);
    final body = landscape ? _landscape(context, window) : _portrait(window);
    final summary = semanticSummary;
    return summary == null
        ? body
        : Semantics(container: true, label: summary, child: body);
  }

  Widget _photoWithAnswer({double? height, required double side}) {
    final overlap = answer == null ? 0.0 : AppSizes.phoneAnswerOverlap;
    final stack = Stack(
      children: [
        Positioned(left: 0, right: 0, top: 0, bottom: overlap, child: photo),
        if (answer != null)
          Positioned(
            left: side,
            right: side,
            bottom: 0,
            child: Align(alignment: Alignment.bottomLeft, child: answer),
          ),
      ],
    );
    return height == null
        ? stack
        : SizedBox(height: height + overlap, child: stack);
  }

  /// Score card + map (or the extra card): the map takes the remaining
  /// height; below its smallest height everything scrolls instead.
  Widget _cards({
    required double side,
    required double fixedAbove,
    required double scoreHeight,
    required double mapMin,
    Widget? leading,
  }) {
    return LayoutBuilder(
      builder: (context, c) {
        const gap = AppSpacing.s12;
        final need = fixedAbove + gap + scoreHeight + gap + mapMin;
        final fits = c.maxHeight.isFinite && c.maxHeight >= need;
        final pad = EdgeInsets.symmetric(horizontal: side);
        Widget lower({required bool flexible}) {
          if (map != null) {
            return flexible
                ? Expanded(child: map!)
                : SizedBox(height: mapMin, child: map);
          }
          final card = extra ?? const SizedBox.shrink();
          return flexible
              ? Expanded(
                  child: Align(alignment: Alignment.topCenter, child: card),
                )
              : card;
        }

        final children = <Widget>[
          ?leading,
          const SizedBox(height: gap),
          Padding(padding: pad, child: score),
          const SizedBox(height: gap),
        ];
        if (fits) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...children,
              Expanded(
                child: Padding(
                  padding: pad,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [lower(flexible: true)],
                  ),
                ),
              ),
            ],
          );
        }
        return SingleChildScrollView(
          key: const ValueKey('phone-result-scroll'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...children,
              Padding(padding: pad, child: lower(flexible: false)),
            ],
          ),
        );
      },
    );
  }

  Widget _portrait(Size window) {
    const side = AppSizes.phoneSideInset;
    final photoH = photoHeight(window);
    final overlap = answer == null ? 0.0 : AppSizes.phoneAnswerOverlap;
    final flap = flapHeight(window, landscape: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        topBar,
        Expanded(
          child: _cards(
            side: side,
            fixedAbove: photoH + overlap,
            scoreHeight: scoreCardEstimate(flap),
            mapMin: AppSizes.phoneResultMapMin,
            leading: _photoWithAnswer(height: photoH, side: side),
          ),
        ),
        ?error,
        actions,
      ],
    );
  }

  Widget _landscape(BuildContext context, Size window) {
    final pad = MediaQuery.paddingOf(context);
    final sideWidth = (window.width * 0.45).clamp(
      280.0,
      AppSizes.mobileLandscapeSidebar,
    );
    const side = AppSpacing.s12;
    final flap = flapHeight(window, landscape: true);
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
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: side),
                    child: _photoWithAnswer(side: side),
                  ),
                ),
                SizedBox(
                  width: sideWidth.toDouble(),
                  child: MediaQuery.removePadding(
                    context: context,
                    removeLeft: true,
                    removeRight: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _cards(
                            side: side,
                            fixedAbove: 0,
                            scoreHeight: PhoneScoreCard.compactEstimate(
                              flap,
                              penalty: true,
                            ),
                            mapMin: AppSizes.phoneResultMapMinLandscape,
                          ),
                        ),
                        ?error,
                        actions,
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

/// Navy round score card of the phone result: the round score on leaves
/// with "puan bu tur" beside them, then the "Zaman" and "Yer" bars side by
/// side and, when hints were opened, the penalty line.
class PhoneScoreCard extends StatelessWidget {
  const PhoneScoreCard({
    super.key,
    required this.scoreText,
    required this.scoreSemantic,
    required this.caption,
    required this.flapHeight,
    required this.time,
    required this.place,
    this.penaltyText,
    this.minSlots = 4,
    this.compact = false,
    this.blank = false,
    this.animate = true,
  });

  final String scoreText;
  final String scoreSemantic;

  /// Result sequence (A12.3): empty leaves until the score turns in.
  final bool blank;
  final bool animate;

  /// Landscape phone: one row, the leaves (penalty under them) beside the
  /// "Zaman" / "Yer" bars stacked; no "puan bu tur" caption (the leaves
  /// carry the spoken label), so the map below gets the room.
  final bool compact;

  /// Leaf slots the board keeps; 1 for the timed-out "0".
  final int minSlots;

  /// "puan bu tur"
  final String caption;
  final double flapHeight;
  final DockScoreBar? time;
  final DockScoreBar? place;
  final String? penaltyText;

  /// Height of the [compact] card: a safe estimate (the bars' label rows
  /// measured with a margin) for the fit-or-scroll decision.
  static double compactEstimate(double flap, {required bool penalty}) {
    const pad = AppSizes.phoneResultCardPaddingCompact;
    final label = AppTextStyles.sideTitleSmall.fontSize! * 1.4;
    final bars =
        2 * (label + AppSpacing.s6 + AppSizes.resultBarHeight) + AppSpacing.s8;
    final left = flap + (penalty ? AppSpacing.s4 + label : 0);
    return 2 * pad + math.max(bars, left) + AppSpacing.s8;
  }

  Widget _flaps(double width) => SizedBox(
    width: width,
    height: flapHeight,
    child: FlapNumber(
      key: const ValueKey('round-score-flaps'),
      text: scoreText,
      minSlots: minSlots,
      leafHeight: flapHeight,
      semanticLabel: scoreSemantic,
      blank: blank,
      animate: animate,
      stagger: AppMotion.flapStagger,
    ),
  );

  Widget? get _penalty => penaltyText == null
      ? null
      : Text(
          penaltyText!,
          key: const ValueKey('round-hint-penalty'),
          style: AppTextStyles.sideMuted.copyWith(color: AppColors.onDockMuted),
          maxLines: 2,
        );

  Widget _compact(double boardWidth) {
    return LayoutBuilder(
      builder: (context, box) {
        final width = math.min(boardWidth, box.maxWidth * 0.5);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _flaps(width),
                if (_penalty != null) ...[
                  const SizedBox(height: AppSpacing.s4),
                  SizedBox(width: width, child: _penalty),
                ],
              ],
            ),
            const SizedBox(width: AppSpacing.s12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ?time,
                  if (time != null && place != null)
                    const SizedBox(height: AppSpacing.s8),
                  ?place,
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final boardWidth = flapPanelBoardWidth(
      scoreText,
      leafHeight: flapHeight,
      leafAspect: AppSizes.phoneResultLeafAspect,
      minSlots: minSlots,
    );
    if (compact) {
      return Container(
        key: const ValueKey('phone-score-card'),
        padding: const EdgeInsets.all(AppSizes.phoneResultCardPaddingCompact),
        decoration: BoxDecoration(
          color: AppColors.dock,
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: _compact(boardWidth),
      );
    }
    return Container(
      key: const ValueKey('phone-score-card'),
      padding: const EdgeInsets.all(AppSizes.phoneResultCardPadding),
      decoration: BoxDecoration(
        color: AppColors.dock,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, box) {
              // The board takes the width it needs; the caption keeps at
              // least [AppSizes.phoneScoreCaptionMin] beside it.
              final width = math.max(
                0.0,
                math.min(
                  boardWidth,
                  box.maxWidth - AppSpacing.s12 - AppSizes.phoneScoreCaptionMin,
                ),
              );
              return Row(
                children: [
                  _flaps(width),
                  const SizedBox(width: AppSpacing.s12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ExcludeSemantics(
                          child: Text(
                            caption,
                            style: AppTextStyles.sideMuted.copyWith(
                              color: AppColors.onDock,
                            ),
                            maxLines: 2,
                          ),
                        ),
                        ?_penalty,
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
          if (time != null || place != null) ...[
            const SizedBox(height: AppSpacing.s12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (time != null) Expanded(child: time!),
                if (time != null && place != null)
                  const SizedBox(width: AppSpacing.s16),
                if (place != null) Expanded(child: place!),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
