import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../../../core/theme/app_sizes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/dock_year_slider.dart';
import '../../../core/widgets/film_frame.dart';
import '../../../core/widgets/photo_stage.dart';

/// Phase whose side column is being sized.
enum DesktopPhase { guessing, result }

/// One step of the side column's height ladder (A12.2). Low windows walk
/// down the ladder in order: smaller gaps and paddings, smaller flaps,
/// then the "5.000 puan" texts and card titles go (result: the timeline
/// simplifies first).
class DesktopTier {
  const DesktopTier({
    required this.name,
    required this.gap,
    required this.darkPadding,
    required this.lightPadding,
    required this.statusHeight,
    required this.actionHeight,
    required this.flapCap,
    required this.titles,
    required this.points,
    required this.minMap,
    this.timeline = true,
    this.verdict = true,
    this.smallTitles = false,
  });

  final String name;
  final double gap;
  final double darkPadding;
  final double lightPadding;
  final double statusHeight;
  final double actionHeight;
  final double flapCap;

  /// Card titles shown ("Ne zaman?", "Nerede?"); the result keeps them but
  /// smaller ([smallTitles]).
  final bool titles;

  /// "5.000 puan" shown.
  final bool points;

  /// Result: the timeline is drawn (else only the year verdict).
  final bool timeline;

  /// Result: the year verdict line under the time bar ("5 yıl fark"); the
  /// lowest tier keeps it only in the spoken summary.
  final bool verdict;
  final bool smallTitles;

  /// Smallest map this tier accepts before the next one is tried.
  final double minMap;
}

const _guessTiers = [
  DesktopTier(
    name: 'normal',
    gap: AppSizes.desktopCardGap,
    darkPadding: AppSizes.desktopDarkPadding,
    lightPadding: AppSizes.desktopLightPadding,
    statusHeight: AppSizes.desktopStatusHeight,
    actionHeight: AppSizes.desktopActionHeight,
    flapCap: AppSizes.desktopYearFlapMax,
    titles: true,
    points: true,
    minMap: 200,
  ),
  DesktopTier(
    name: 'spaces',
    gap: AppSizes.desktopCardGapReduced,
    darkPadding: AppSizes.desktopDarkPaddingReduced,
    lightPadding: AppSizes.desktopLightPaddingReduced,
    statusHeight: AppSizes.desktopStatusHeightReduced,
    actionHeight: AppSizes.desktopActionHeightReduced,
    flapCap: AppSizes.desktopYearFlapMax,
    titles: true,
    points: true,
    minMap: 180,
  ),
  DesktopTier(
    name: 'flaps',
    gap: AppSizes.desktopCardGapReduced,
    darkPadding: AppSizes.desktopDarkPaddingReduced,
    lightPadding: AppSizes.desktopLightPaddingReduced,
    statusHeight: AppSizes.desktopStatusHeightReduced,
    actionHeight: AppSizes.desktopActionHeightReduced,
    flapCap: AppSizes.desktopYearFlapReduced,
    titles: true,
    points: true,
    minMap: 150,
  ),
  DesktopTier(
    name: 'labels',
    gap: AppSizes.desktopCardGapReduced,
    darkPadding: AppSizes.desktopDarkPaddingReduced,
    lightPadding: AppSizes.desktopLightPaddingReduced,
    statusHeight: AppSizes.desktopStatusHeightTiny,
    actionHeight: AppSizes.desktopActionHeightSmall,
    flapCap: AppSizes.desktopYearFlapSmall,
    titles: false,
    points: false,
    minMap: 140,
  ),
  DesktopTier(
    name: 'tiny',
    gap: AppSizes.desktopCardGapTiny,
    darkPadding: AppSizes.desktopDarkPaddingTiny,
    lightPadding: AppSizes.desktopLightPaddingTiny,
    statusHeight: AppSizes.desktopStatusHeightTiny,
    actionHeight: AppSizes.desktopActionHeightTiny,
    flapCap: AppSizes.desktopYearFlapTiny,
    titles: false,
    points: false,
    minMap: 0,
  ),
];

const _resultTiers = [
  DesktopTier(
    name: 'normal',
    gap: AppSizes.desktopCardGap,
    darkPadding: AppSizes.desktopDarkPadding,
    lightPadding: AppSizes.desktopLightPadding,
    statusHeight: AppSizes.desktopStatusHeight,
    actionHeight: AppSizes.desktopActionHeight,
    flapCap: AppSizes.desktopScoreFlapMax,
    titles: true,
    points: true,
    minMap: 160,
  ),
  DesktopTier(
    name: 'simple',
    gap: AppSizes.desktopCardGap,
    darkPadding: AppSizes.desktopDarkPadding,
    lightPadding: AppSizes.desktopLightPadding,
    statusHeight: AppSizes.desktopStatusHeight,
    actionHeight: AppSizes.desktopActionHeight,
    flapCap: AppSizes.desktopScoreFlapMax,
    titles: true,
    points: true,
    timeline: false,
    minMap: 170,
  ),
  DesktopTier(
    name: 'spaces',
    gap: AppSizes.desktopCardGapReduced,
    darkPadding: AppSizes.desktopDarkPaddingReduced,
    lightPadding: AppSizes.desktopLightPaddingReduced,
    statusHeight: AppSizes.desktopStatusHeightReduced,
    actionHeight: AppSizes.desktopActionHeightReduced,
    flapCap: AppSizes.desktopScoreFlapMax,
    titles: true,
    points: true,
    timeline: false,
    minMap: 160,
  ),
  DesktopTier(
    name: 'flaps',
    gap: AppSizes.desktopCardGapReduced,
    darkPadding: AppSizes.desktopDarkPaddingReduced,
    lightPadding: AppSizes.desktopLightPaddingReduced,
    statusHeight: AppSizes.desktopStatusHeightReduced,
    actionHeight: AppSizes.desktopActionHeightReduced,
    flapCap: AppSizes.desktopScoreFlapReduced,
    titles: true,
    points: true,
    timeline: false,
    minMap: 150,
  ),
  DesktopTier(
    name: 'labels',
    gap: AppSizes.desktopCardGapReduced,
    darkPadding: AppSizes.desktopDarkPaddingReduced,
    lightPadding: AppSizes.desktopLightPaddingReduced,
    statusHeight: AppSizes.desktopStatusHeightTiny,
    actionHeight: AppSizes.desktopActionHeightSmall,
    flapCap: AppSizes.desktopScoreFlapSmall,
    titles: true,
    smallTitles: true,
    points: false,
    timeline: false,
    minMap: 140,
  ),
  DesktopTier(
    name: 'tiny',
    gap: AppSizes.desktopCardGapTiny,
    darkPadding: AppSizes.desktopDarkPaddingTiny,
    lightPadding: AppSizes.desktopLightPaddingTiny,
    statusHeight: AppSizes.desktopStatusHeightTiny,
    actionHeight: AppSizes.desktopActionHeightTiny,
    flapCap: AppSizes.desktopScoreFlapTiny,
    titles: true,
    smallTitles: true,
    points: false,
    timeline: false,
    verdict: false,
    minMap: 0,
  ),
];

/// Sizes of the desktop guess / result screen (A12.2), from the window alone:
/// the film column on the left, the side column of cards on the right.
class DesktopGuessMetrics {
  DesktopGuessMetrics._(this.window, this.phase, this.tier);

  factory DesktopGuessMetrics.of(
    Size window, {
    DesktopPhase phase = DesktopPhase.guessing,
  }) {
    final tiers = phase == DesktopPhase.guessing ? _guessTiers : _resultTiers;
    for (final tier in tiers) {
      final m = DesktopGuessMetrics._(window, phase, tier);
      if (m.mapHeight >= tier.minMap) return m;
    }
    return DesktopGuessMetrics._(window, phase, tiers.last);
  }

  final Size window;
  final DesktopPhase phase;
  final DesktopTier tier;

  static const double margin = AppSizes.desktopMargin;

  /// Width of the side column.
  double get sideWidth => (window.width * AppSizes.desktopSideShare)
      .clamp(AppSizes.desktopSideMin, AppSizes.desktopSideMax)
      .toDouble();

  /// Width of the film column (from the window's left edge, holes included).
  double get filmWidth =>
      window.width - margin - AppSizes.desktopColumnGap - sideWidth;

  /// Film holes above and below the photo.
  bool get perforations => window.height >= AppSizes.filmPerforationsMinHeight;

  /// The photo frame (white border included) in window coordinates.
  Rect get photoFrame {
    final top = perforations ? FilmFrame.rowHeight : margin;
    return Rect.fromLTWH(
      margin,
      top,
      filmWidth - margin,
      window.height - 2 * top,
    );
  }

  /// The photo itself (inside the white border).
  Rect get photoRect => photoFrame.deflate(AppSizes.photoFrameBorder);

  /// Height the side column gets.
  double get sideHeight => window.height - 2 * margin;

  /// Year flap height: the tier's cap, never taller than
  /// [AppSizes.flapPanelMaxAspect] times the leaf width.
  double get flapHeight {
    final pad = tier.darkPadding;
    final inner = phase == DesktopPhase.guessing
        ? sideWidth - 2 * pad - AppSizes.desktopEraWidth - 8
        : (sideWidth - 2 * pad) * 0.66;
    final leaf = (inner - 3 * 7) / 4;
    return math.min(tier.flapCap, leaf * AppSizes.flapPanelMaxAspect);
  }

  bool get hintIconOnly => sideWidth < AppSizes.desktopHintIconBelow;

  double get _titleRow => AppSizes.desktopCardTitleRow;

  /// Navy year card (guessing).
  double get yearCardHeight =>
      2 * tier.darkPadding +
      (tier.titles || tier.points ? _titleRow + tier.gap : 0) +
      flapHeight +
      tier.gap +
      DockYearSlider.height +
      tier.gap +
      AppSizes.buttonHeight44;

  /// Header of the "Nerede?" card: title row and (worst case) the place on
  /// a second line; without titles only the place line.
  double get whereHeaderHeight => tier.titles
      ? _titleRow + AppSizes.desktopPlaceLine
      : AppSizes.desktopPlaceLine;

  /// Gap between a card's header and its body.
  double get innerGap => tier.gap;

  /// Result cards.
  double get resultHeaderHeight => tier.smallTitles ? 26 : _titleRow;

  double get scoreCardHeight => 2 * tier.darkPadding + flapHeight;

  double get timeCardHeight =>
      2 * tier.lightPadding +
      resultHeaderHeight +
      AppSpacing.s8 +
      AppSizes.resultBarHeight +
      (tier.timeline ? AppSpacing.s10 + AppSizes.resultTimelineHeight : 0) +
      (tier.verdict ? AppSpacing.s8 + AppSizes.desktopPlaceLine : 0);

  /// Room the map gets in the side column.
  double get mapHeight {
    final cards = phase == DesktopPhase.guessing
        ? tier.statusHeight +
              yearCardHeight +
              tier.actionHeight +
              3 * tier.gap +
              2 * tier.lightPadding +
              whereHeaderHeight +
              innerGap
        : tier.statusHeight +
              scoreCardHeight +
              timeCardHeight +
              tier.actionHeight +
              4 * tier.gap +
              2 * tier.lightPadding +
              resultHeaderHeight +
              AppSpacing.s8 +
              AppSizes.resultBarHeight +
              AppSpacing.s10;
    return sideHeight - cards;
  }

  /// Rectangle of the enlarged map, in window coordinates: anchored at the
  /// photo's bottom-right corner, [AppSizes.mapEnlargedShare] of the photo
  /// in both directions, never over the help button row at the top.
  Rect get enlargedMapRect {
    final photo = photoRect;
    const inset = AppSizes.photoOverlayInset;
    final maxHeight =
        photo.height - 2 * inset - PhotoStage.controlsHeight - inset;
    final w = math.max(
      0.0,
      math.min(
        photo.width * AppSizes.mapEnlargedShare,
        photo.width - 2 * inset,
      ),
    );
    final h = math.max(
      0.0,
      math.min(photo.height * AppSizes.mapEnlargedShare, maxHeight),
    );
    return Rect.fromLTWH(
      photo.right - inset - w,
      photo.bottom - inset - h,
      w,
      h,
    );
  }

  /// The photo buttons become a column (icon-only fit button) while the
  /// enlarged map would cover the end of their row.
  bool get photoControlsColumnWhenEnlarged {
    const rowWidth = 2 * AppSizes.photoControlHeight + 16 + 180;
    final free = enlargedMapRect.left - photoRect.left;
    return free < AppSizes.photoOverlayInset + rowWidth + 12;
  }
}
