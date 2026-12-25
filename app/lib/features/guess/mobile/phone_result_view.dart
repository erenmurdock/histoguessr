import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_sizes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/flap_number.dart';
import '../../../core/widgets/inline_score_bar.dart';
import 'phone_metrics.dart';

/// Phone round result (A12.4b, design 07): the top row, the photo in all the
/// remaining height with the white answer card inside its bottom-left
/// corner, the one-row navy score card, the map card and the fixed action
/// row. The page never scrolls. [landscape]: the photo on the left, the
/// cards and the action row in a column on the right.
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
    this.gainBadge,
  });

  /// "+544" (A12.3): drawn over the photo, left of its full-screen button.
  final Widget? gainBadge;

  final Widget topBar;
  final Widget photo;

  /// White answer card in the photo's bottom-left corner.
  final Widget? answer;

  /// Navy round score card ([PhoneScoreCard]).
  final Widget score;

  /// White card holding the result map.
  final Widget? map;

  /// Card shown when there is no map ("Süre doldu").
  final Widget? extra;
  final Widget actions;
  final Widget? error;

  /// Spoken summary of the round (score, time, place).
  final String? semanticSummary;
  final bool landscape;

  @override
  Widget build(BuildContext context) {
    final window = PhoneResultMetrics.usable(context);
    final body = landscape ? _landscape(context, window) : _portrait(window);
    final summary = semanticSummary;
    return summary == null
        ? body
        : Semantics(container: true, label: summary, child: body);
  }

  Widget _photoWithAnswer() {
    const inset = AppSizes.phoneResultInset;
    return Stack(
      fit: StackFit.expand,
      children: [
        photo,
        if (answer != null)
          Positioned(
            left: inset,
            right: inset,
            top: AppSpacing.s8,
            bottom: inset,
            child: Align(
              alignment: Alignment.bottomLeft,
              // A very long answer on a very low photo scrolls in place.
              child: SingleChildScrollView(child: answer),
            ),
          ),
        if (gainBadge != null)
          Positioned(
            top: AppSpacing.s12,
            // The button's inset and size, and a gap.
            right: AppSpacing.s12 + AppSizes.minTouchTarget + AppSpacing.s8,
            child: gainBadge!,
          ),
      ],
    );
  }

  Widget _portrait(Size window) {
    const gap = SizedBox(height: AppSpacing.s10);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        topBar,
        Expanded(child: _photoWithAnswer()),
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
                    AppSizes.phoneResultInset,
                    AppSpacing.s12,
                    AppSizes.phoneResultInset,
                    0,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      score,
                      gap,
                      SizedBox(
                        height: PhoneResultMetrics.mapHeight(window),
                        child: map ?? extra,
                      ),
                    ],
                  ),
                ),
                ?error,
                actions,
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _landscape(BuildContext context, Size window) {
    final pad = MediaQuery.paddingOf(context);
    const side = AppSpacing.s12;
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
                Expanded(child: _photoWithAnswer()),
                SizedBox(
                  width: PhoneResultMetrics.landscapeSide(window),
                  child: MediaQuery.removePadding(
                    context: context,
                    removeLeft: true,
                    removeRight: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: _landscapeCards(side)),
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

  /// Score card + map; the map takes the remaining height, below its
  /// smallest height the cards scroll instead.
  Widget _landscapeCards(double side) => LayoutBuilder(
    builder: (context, c) {
      const mapMin = AppSizes.phoneResultMapMinLandscape;
      final need = PhoneScoreCard.heightEstimate + 2 * AppSpacing.s8 + mapMin;
      final fits = c.maxHeight >= need;
      final lower = map ?? extra ?? const SizedBox.shrink();
      final column = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: AppSpacing.s8),
          score,
          const SizedBox(height: AppSpacing.s8),
          if (fits)
            Expanded(child: lower)
          else if (map != null)
            SizedBox(height: mapMin, child: lower)
          else
            lower,
        ],
      );
      final padding = EdgeInsets.symmetric(horizontal: side);
      return fits
          ? Padding(padding: padding, child: column)
          : SingleChildScrollView(
              key: const ValueKey('phone-result-scroll'),
              padding: padding,
              child: column,
            );
    },
  );
}

/// Navy round score card of the phone result: the round score on leaves and,
/// beside it, the "Zaman" and "Yer" bars (and the hint penalty) in one row.
class PhoneScoreCard extends StatelessWidget {
  const PhoneScoreCard({
    super.key,
    required this.scoreText,
    required this.scoreSemantic,
    required this.time,
    required this.place,
    this.penaltyText,
    this.blank = false,
    this.animate = true,
    this.boardShare = 0.5,
  });

  /// Largest share of the card the leaves take (less when the bar labels
  /// are long).
  final double boardShare;

  final String scoreText;
  final String scoreSemantic;

  /// Result sequence (A12.3): empty leaves until the score turns in.
  final bool blank;
  final bool animate;

  final InlineScoreBar? time;
  final InlineScoreBar? place;
  final String? penaltyText;

  /// Safe height for the fit-or-scroll decision of the sideways layout.
  static const double heightEstimate = 88;

  @override
  Widget build(BuildContext context) {
    const flap = AppSizes.phoneResultFlap;
    final boardWidth = flapPanelBoardWidth(
      scoreText,
      leafHeight: flap,
      leafAspect: AppSizes.phoneResultLeafAspect,
      size: FlapSize.board,
    );
    final penalty = penaltyText;
    return Container(
      key: const ValueKey('phone-score-card'),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s12,
        vertical: AppSpacing.s10,
      ),
      decoration: BoxDecoration(
        color: AppColors.dock,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: LayoutBuilder(
        builder: (context, box) => Row(
          children: [
            SizedBox(
              width: math.min(boardWidth, box.maxWidth * boardShare),
              height: flap,
              child: FlapNumber(
                key: const ValueKey('round-score-flaps'),
                text: scoreText,
                size: FlapSize.board,
                leafHeight: flap,
                semanticLabel: scoreSemantic,
                blank: blank,
                animate: animate,
                stagger: AppMotion.flapStagger,
              ),
            ),
            const SizedBox(width: AppSpacing.s14),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ?time,
                  if (time != null && place != null)
                    const SizedBox(height: AppSpacing.s6),
                  ?place,
                  if (penalty != null)
                    Text(
                      penalty,
                      key: const ValueKey('round-hint-penalty'),
                      maxLines: 1,
                      style: AppTextStyles.labelSmall.copyWith(
                        color: AppColors.onDockMuted,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
