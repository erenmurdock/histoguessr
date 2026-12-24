import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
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
  static double flapHeight(Size window, {required bool landscape}) =>
      landscape || window.height < AppSizes.phoneCompactBelowHeight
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
    required double flap,
    Widget? leading,
  }) {
    return LayoutBuilder(
      builder: (context, c) {
        const gap = AppSpacing.s12;
        final need =
            fixedAbove +
            gap +
            scoreCardEstimate(flap) +
            gap +
            AppSizes.phoneResultMapMin;
        final fits = c.maxHeight.isFinite && c.maxHeight >= need;
        final pad = EdgeInsets.symmetric(horizontal: side);
        Widget lower({required bool flexible}) {
          if (map != null) {
            return flexible
                ? Expanded(child: map!)
                : SizedBox(height: AppSizes.phoneResultMapMin, child: map);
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
            flap: flap,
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
                          child: _cards(side: side, fixedAbove: 0, flap: flap),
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
  });

  final String scoreText;
  final String scoreSemantic;

  /// Leaf slots the board keeps; 1 for the timed-out "0".
  final int minSlots;

  /// "puan bu tur"
  final String caption;
  final double flapHeight;
  final DockScoreBar? time;
  final DockScoreBar? place;
  final String? penaltyText;

  @override
  Widget build(BuildContext context) {
    final boardWidth = flapPanelBoardWidth(
      scoreText,
      leafHeight: flapHeight,
      leafAspect: AppSizes.phoneResultLeafAspect,
      minSlots: minSlots,
    );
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
                  SizedBox(
                    width: width,
                    child: SizedBox(
                      height: flapHeight,
                      child: FlapNumber(
                        key: const ValueKey('round-score-flaps'),
                        text: scoreText,
                        minSlots: minSlots,
                        leafHeight: flapHeight,
                        semanticLabel: scoreSemantic,
                      ),
                    ),
                  ),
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
                        if (penaltyText != null)
                          Text(
                            penaltyText!,
                            key: const ValueKey('round-hint-penalty'),
                            style: AppTextStyles.sideMuted.copyWith(
                              color: AppColors.onDockMuted,
                            ),
                            maxLines: 2,
                          ),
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
