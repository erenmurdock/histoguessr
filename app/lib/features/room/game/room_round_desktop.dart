import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../../../core/navigation/open_home.dart';
import '../../../core/providers.dart';
import '../../../core/map/guess_map.dart';
import '../../../core/storage/image_variant.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_page_theme.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_room_theme.dart';
import '../../../core/theme/app_sizes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/brand_logo.dart';
import '../../../core/widgets/developing_photo.dart';
import '../../../core/widgets/film_frame.dart';
import '../../../core/widgets/flap_number.dart';
import '../../../core/widgets/focus_ring_ground.dart';
import '../../../core/widgets/guess_side_panel.dart';
import '../../../core/widgets/image_kind_badge.dart';
import '../../../core/widgets/interactive_surface.dart';
import '../../../core/widgets/photo_stage.dart';
import '../../../core/widgets/place_year_text.dart';
import '../../../core/widgets/room_guessed_strip.dart';
import '../../../core/widgets/room_ranking_list.dart';
import '../../../core/widgets/room_seats.dart';
import '../../../core/widgets/room_status_card.dart';
import '../../../core/widgets/room_waiting_tiles.dart';
import '../../../l10n/where_card_labels_l10n.dart';
import '../../../l10n/year_slider_labels_l10n.dart';
import '../../guess/desktop/desktop_metrics.dart';
import '../../guess/guess_providers.dart';
import 'room_game_actions.dart';
import 'room_game_metrics.dart';
import 'room_round_data.dart';
import 'room_round_parts.dart';

/// White frame of the film strip with [child] in it (designs Oyun, Sonuc and
/// Bitis).
class RoomFilm extends StatelessWidget {
  const RoomFilm({super.key, required this.metrics, required this.child});

  final DesktopGuessMetrics metrics;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final edge = metrics.perforations ? 0.0 : DesktopGuessMetrics.margin;
    return FilmFrame(
      perforations: metrics.perforations,
      childPadding: EdgeInsets.only(
        left: DesktopGuessMetrics.margin,
        top: edge,
        bottom: edge,
      ),
      child: Container(
        key: const ValueKey('room-film'),
        padding: const EdgeInsets.all(AppSizes.photoFrameBorder),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(
            AppRadius.card - AppSizes.photoFrameBorder,
          ),
          child: child,
        ),
      ),
    );
  }
}

/// PastPin (the home page) and, unless the page has a written one, the door.
class RoomLogoBox extends ConsumerWidget {
  const RoomLogoBox({super.key, this.onLeave, this.bordered = false});

  final VoidCallback? onLeave;

  /// Over the map: a dark edge.
  final bool bordered;

  /// Width of both boxes together.
  static double width({bool leave = true}) =>
      roomTextWidth(
        BrandLogo.brandName,
        AppTextStyles.title1.copyWith(fontSize: _logo, letterSpacing: -0.5),
      ) +
      2 * AppSpacing.s20 +
      (leave ? AppSpacing.s8 + AppRoomSizes.logoBox : 0);

  static const double _logo = 31;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      PointerInterceptor(
        child: InteractiveSurface(
          semanticLabel: BrandLogo.brandName,
          onTap: ref.read(openHomeProvider),
          radius: AppRadius.card,
          builder: (context, hovered) => Container(
            height: AppRoomSizes.logoBox,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s20),
            decoration: BoxDecoration(
              color: hovered ? AppColors.surfaceRaised : AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: bordered
                  ? Border.all(
                      width: AppRoomSizes.pinLabelBorder,
                      color: AppColors.textPrimary,
                    )
                  : null,
            ),
            child: const BrandLogo(size: _logo),
          ),
        ),
      ),
      if (onLeave case final leave?) ...[
        const SizedBox(width: AppSpacing.s8),
        PointerInterceptor(
          child: RoomLeaveIcon(
            onPressed: leave,
            size: AppRoomSizes.logoBox,
            bordered: bordered,
          ),
        ),
      ],
    ],
  );
}

/// The desktop's page around the map (A13.6): what lies under it.
class RoomDesktopPage extends ConsumerWidget {
  const RoomDesktopPage({
    super.key,
    required this.stage,
    required this.data,
    required this.actions,
    required this.place,
    required this.mapOpen,
  });

  final RoomDesktopStage stage;
  final RoomRoundData data;
  final RoomGameActions actions;

  /// The place near my pin.
  final String place;
  final bool mapOpen;

  DesktopTier get _t => stage.tier;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = data;
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: stage.film.filmWidth,
          child: RoomFilm(
            metrics: stage.film,
            child: d is RoomPlayData
                ? _photo(context, ref, d)
                : const ColoredBox(color: AppColors.film),
          ),
        ),
        Positioned.fromRect(
          rect: stage.side,
          child: Column(
            key: const ValueKey('room-side'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RoomStatusCard(
                round: d.round,
                roundCount: d.roundCount,
                roundsSemantic: d.roundsSemantic,
                clock: d.clock(phone: false),
                height: _t.statusHeight,
                horizontalPadding: _t.lightPadding,
              ),
              SizedBox(height: stage.gap),
              ...switch (d) {
                final RoomPlayData p when p.view == RoomStageView.sent => _sent(
                  p,
                ),
                final RoomPlayData p => _guessing(p),
                final RoomResultData r => _result(r),
              },
            ],
          ),
        ),
      ],
    );
  }

  // ---- photo ---------------------------------------------------------------

  Widget _photo(BuildContext context, WidgetRef ref, RoomPlayData d) {
    final l = d.l;
    final urls = ref.watch(imageUrlBuilderProvider);
    final imageFor = ref.watch(guessImageProviderProvider);
    final real = d.image.kind != 'ai';
    const inset = AppSizes.photoOverlayInset;
    return Stack(
      fit: StackFit.expand,
      children: [
        DevelopingPhoto(
          key: ValueKey('photo-${d.phase.gameNo}-${d.round}'),
          image: imageFor(d.image.urlFor(urls)),
          preview: imageFor(d.image.urlFor(urls, variant: ImageVariant.thumb)),
          builder: (context, shown) => PhotoStage(
            image: shown,
            imageSize: roomImageSize(d.image),
            labels: roomPhotoLabels(l),
            semanticLabel: l.guessPhotoSemantic,
            // The enlarged map covers the lower right corner.
            placement: mapOpen
                ? stage.film.photoControlsColumnWhenEnlarged
                      ? PhotoControlsPlacement.bottomLeftColumn
                      : PhotoControlsPlacement.bottomLeft
                : PhotoControlsPlacement.bottomRight,
          ),
        ),
        Positioned(
          left: inset,
          top: inset,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RoomLogoBox(onLeave: actions.leave),
              const SizedBox(height: AppSpacing.s8),
              ImageKindBadge(
                kind: real ? ImageKind.real : ImageKind.ai,
                label: real ? l.guessKindReal : l.guessKindAi,
              ),
            ],
          ),
        ),
        Positioned(
          right: inset,
          top: inset,
          child: RoomGuessedStrip(
            key: const ValueKey('room-strip'),
            faces: d.strip,
            count: l.roomGuessedCount(d.done, d.people),
            word: l.roomGuessedWord,
            semanticLabel: d.guessedSemantic,
            maxWidth:
                stage.film.photoRect.width -
                2 * inset -
                RoomLogoBox.width() -
                AppSpacing.s12,
          ),
        ),
      ],
    );
  }

  // ---- cards ------------------------------------------------------------------

  Widget _card(double height, Widget child, {bool dark = false, Key? key}) =>
      SizedBox(
        height: height,
        child: GuessSideCard(
          key: key,
          dark: dark,
          padding: EdgeInsets.all(dark ? _t.darkPadding : _t.lightPadding),
          child: child,
        ),
      );

  /// The white card; the map itself is drawn over its lower part.
  Widget _where(RoomPlayData d) {
    final wl = d.l.whereLabels;
    final placeText = Text(
      place,
      key: const ValueKey('where-place'),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTextStyles.sideMuted,
    );
    return _card(
      stage.where.height,
      Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          height: stage.whereHeader,
          child: !_t.titles
              ? placeText
              : Row(
                  children: [
                    Semantics(
                      header: true,
                      child: Text(wl.title, style: AppTextStyles.sideTitle),
                    ),
                    const SizedBox(width: AppSpacing.s10),
                    Expanded(child: placeText),
                    if (_t.points) ...[
                      const SizedBox(width: AppSpacing.s8),
                      Text(wl.maxPoints, style: AppTextStyles.sideMuted),
                    ],
                  ],
                ),
        ),
      ),
      key: const ValueKey('where-card'),
    );
  }

  List<Widget> _guessing(RoomPlayData d) {
    final l = d.l;
    return [
      _card(
        stage.film.yearCardHeight,
        YearPanel(
          year: d.year,
          maxYear: d.maxYear,
          onChanged: actions.setYear,
          flapHeight: stage.film.flapHeight,
          gap: _t.gap,
          showTitle: _t.titles,
          showPoints: _t.points,
          labels: YearPanelLabels(
            year: l.yearSliderLabels,
            flapSemantic: l.guessYearFlapSemantic,
            points: l.yearSliderMaxPoints,
          ),
        ),
        dark: true,
        key: const ValueKey('year-card'),
      ),
      SizedBox(height: stage.gap),
      _where(d),
      SizedBox(height: stage.gap),
      RoomActionButton(
        key: const ValueKey('room-submit'),
        label: d.sending ? l.guessSubmitting : l.guessSubmit,
        onPressed: d.draft.canSubmit ? actions.submit : null,
        height: _t.actionHeight,
        fontSize: _t.actionHeight < AppRoomSizes.skipLow ? 28 : 34,
      ),
    ];
  }

  Widget _title(String text, [String? note]) => SizedBox(
    height: AppSizes.desktopCardTitleRow,
    child: Row(
      children: [
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Semantics(
              header: true,
              liveRegion: true,
              child: Text(
                text,
                style: AppTextStyles.sideTitle.copyWith(
                  color: AppColors.onDock,
                ),
              ),
            ),
          ),
        ),
        if (note != null) ...[
          const SizedBox(width: AppSpacing.s8),
          Text(
            note,
            style: AppTextStyles.sideMuted.copyWith(
              color: AppColors.onDockMuted,
            ),
          ),
        ],
      ],
    ),
  );

  List<Widget> _sent(RoomPlayData d) {
    final l = d.l;
    final waiting = d.waiting;
    return [
      _card(
        stage.sentCard,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _title(
              d.timeUp ? l.guessResultTimedOut : l.roomSentTitle,
              d.timeUp ? null : d.sentEra,
            ),
            SizedBox(height: stage.gap),
            Expanded(
              child: d.timeUp
                  ? Text(
                      l.roomTimeUpBody,
                      style: AppPageText.body(
                        17,
                        weight: FontWeight.w600,
                        color: AppColors.roundDone,
                      ),
                    )
                  : Row(
                      children: [
                        Expanded(
                          child: FlapNumber(
                            text: d.sentYear,
                            minSlots: 4,
                            size: FlapSize.panel,
                            leafHeight: stage.sentFlap,
                            semanticLabel: d.yearSemantic,
                            animate: false,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.s14),
                        SizedBox(
                          width: AppRoomSizes.sentPlace,
                          child: Text(
                            place,
                            maxLines: stage.sentFlap < 60 ? 2 : 3,
                            overflow: TextOverflow.ellipsis,
                            style: AppPageText.body(
                              16,
                              weight: FontWeight.w600,
                              color: AppColors.roundDone,
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
        dark: true,
        key: const ValueKey('sent-card'),
      ),
      SizedBox(height: stage.gap),
      _where(d),
      SizedBox(height: stage.gap),
      _card(
        stage.waitCard,
        waiting.isEmpty
            ? _title(l.roomResultComing)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _title(
                    l.roomLeftToGuess('${waiting.length}'),
                    l.roomAnswerAfter,
                  ),
                  SizedBox(height: stage.gap),
                  Expanded(
                    child: RoomWaitingTiles(
                      people: waiting,
                      tileHeight: stage.waitTile,
                    ),
                  ),
                ],
              ),
        dark: true,
        key: const ValueKey('wait-card'),
      ),
    ];
  }

  List<Widget> _result(RoomResultData d) {
    final l = d.l;
    final muted = AppPageText.body(
      14,
      weight: FontWeight.w600,
      height: 1.2,
      color: AppColors.textSecondary,
    );
    return [
      SizedBox(height: stage.roundCard, child: _round(d)),
      SizedBox(height: stage.gap),
      Expanded(
        child: GuessSideCard(
          padding: EdgeInsets.symmetric(
            vertical: _t.lightPadding,
            horizontal: AppSpacing.s10,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: AppRoomSizes.rankHeader,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.s10,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            l.roomRanking,
                            maxLines: 1,
                            style: AppPageText.display(26),
                          ),
                        ),
                      ),
                      ExcludeSemantics(
                        child: Padding(
                          padding: const EdgeInsets.only(top: AppSpacing.s8),
                          child: Row(
                            children: [
                              Text(l.guessResultThisRound, style: muted),
                              SizedBox(
                                width: AppRoomSizes.rankTotal + AppSpacing.s8,
                                child: Text(
                                  l.roomTotal,
                                  textAlign: TextAlign.right,
                                  maxLines: 1,
                                  style: muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: RoomRankingList(
                  entries: d.ranking,
                  rowHeight: stage.rankRow,
                ),
              ),
            ],
          ),
        ),
      ),
      if (stage.skip) ...[
        SizedBox(height: stage.gap),
        RoomActionButton(
          key: const ValueKey('room-skip'),
          label: l.roomSkip,
          onPressed: d.canSkip ? actions.skipResult : null,
          height: stage.skipHeight,
          fontSize: stage.low ? 30 : 36,
        ),
      ],
    ];
  }

  Widget _round(RoomResultData d) {
    final l = d.l;
    final rank = d.myRank;
    final head = SizedBox(
      height: stage.roundHead - (stage.roundBars ? AppSpacing.s8 : 0),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      d.myHeadline,
                      key: const ValueKey('room-my-points'),
                      maxLines: 1,
                      style: AppPageText.display(25, color: AppColors.onDock),
                    ),
                  ),
                ),
                if (d.myDetail.isNotEmpty)
                  Text(
                    d.myDetail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppPageText.body(
                      15,
                      weight: FontWeight.w600,
                      height: 1.25,
                      color: AppColors.roundDone,
                    ),
                  ),
              ],
            ),
          ),
          if (rank != null) ...[
            const SizedBox(width: AppSpacing.s8),
            Text(
              l.roomPlaceNumber(rank),
              semanticsLabel: l.roomPlaceSemantic(rank),
              style: AppPageText.display(
                stage.low ? 40 : 46,
                color: AppColors.accent,
                height: 1,
              ),
            ),
          ],
        ],
      ),
    );
    final mine = d.mine;
    return GuessSideCard(
      key: const ValueKey('round-card'),
      dark: true,
      padding: EdgeInsets.symmetric(horizontal: _t.darkPadding),
      child: !stage.roundBars
          ? head
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                head,
                if (stage.roundFlap > 0)
                  Center(
                    child: SizedBox(
                      height: stage.roundFlap,
                      child: FlapBoard(
                        text: d.points(d.myPoints),
                        semanticLabel: d.myHeadline,
                        height: stage.roundFlap,
                        leafAspect: AppRoomSizes.roundFlapAspect,
                        animate: false,
                      ),
                    ),
                  ),
                DockScoreBar(
                  label: l.guessResultTimeTitle,
                  valueText: l.guessResultPartOf(
                    d.points(mine?.yearScore ?? 0),
                  ),
                  value: mine?.yearScore ?? 0,
                  semanticLabel: l.guessResultTimeBarSemantic,
                ),
                DockScoreBar(
                  label: l.guessResultPlaceTitle,
                  valueText: l.guessResultPartOf(
                    d.points(mine?.locationScore ?? 0),
                  ),
                  value: mine?.locationScore ?? 0,
                  semanticLabel: l.guessResultPlaceBarSemantic,
                ),
              ],
            ),
    );
  }
}

/// What lies over the desktop's result map.
class RoomDesktopResultOver extends StatelessWidget {
  const RoomDesktopResultOver({
    super.key,
    required this.stage,
    required this.data,
    required this.actions,
    required this.map,
  });

  final RoomDesktopStage stage;
  final RoomResultData data;
  final RoomGameActions actions;
  final GuessMapController map;

  static const double _inset = AppSizes.photoOverlayInset;

  /// Width left for "closest" beside the logo.
  static double closestRoom(RoomDesktopStage stage) =>
      stage.map.width - RoomLogoBox.width() - 2 * _inset - AppSpacing.s12;

  static double _photoWidth(RoomDesktopStage s) =>
      s.low ? AppRoomSizes.answerPhotoLow : AppRoomSizes.answerPhoto;
  static double _photoHeight(RoomDesktopStage s) => s.low
      ? AppRoomSizes.answerPhotoHeightLow
      : AppRoomSizes.answerPhotoHeight;
  static double answerHeight(RoomDesktopStage s) =>
      _photoHeight(s) + 2 * AppSpacing.s10;

  @override
  Widget build(BuildContext context) {
    final wl = data.l.whereLabels;
    return FocusRingGround(
      color: AppColors.accentText,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            left: _inset,
            top: _inset,
            child: RoomLogoBox(onLeave: actions.leave, bordered: true),
          ),
          Positioned(
            right: _inset,
            top: _inset,
            child: RoomClosestBox(data: data, maxWidth: closestRoom(stage)),
          ),
          Positioned(
            left: _inset,
            bottom: AppRoomSizes.mapFoot,
            width: stage.answerWidth,
            height: answerHeight(stage),
            child: IgnorePointer(child: _answer()),
          ),
          Positioned(
            right: _inset,
            bottom: AppRoomSizes.mapFoot,
            child: PointerInterceptor(
              child: Column(
                children: [
                  _zoom(LucideIcons.plus, wl.zoomIn, map.zoomIn),
                  const SizedBox(height: AppSpacing.s8),
                  _zoom(LucideIcons.minus, wl.zoomOut, map.zoomOut),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _zoom(IconData icon, String label, VoidCallback onPressed) =>
      AppIconButton(
        icon: icon,
        semanticLabel: label,
        size: AppIconButtonSize.large48,
        onPressed: onPressed,
      );

  Widget _answer() {
    final a = data.answer;
    final small = AppPageText.body(
      15,
      weight: FontWeight.w700,
      height: 1.2,
      color: AppColors.roundDone,
    );
    return Container(
      key: const ValueKey('room-answer'),
      padding: const EdgeInsets.all(AppSpacing.s10),
      decoration: BoxDecoration(
        color: AppColors.dock,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RoomThumb(
            image: data.image,
            width: _photoWidth(stage),
            height: _photoHeight(stage),
          ),
          const SizedBox(width: AppSpacing.s14),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (a != null) RoomAnswerEyebrow(answer: a, style: small),
                Flexible(
                  child: RoomAnswerLine(
                    answer: a,
                    large: stage.low ? 26 : 34,
                    small: stage.low ? 21 : 26,
                  ),
                ),
                if (a?.source case final source?)
                  PlaceYearText(
                    place: source,
                    years: a!.license,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppPageText.body(
                      13,
                      height: 1.25,
                      color: AppColors.onDockMuted,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
