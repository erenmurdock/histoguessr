import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../../../core/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_page_theme.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_room_theme.dart';
import '../../../core/theme/app_sizes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/developing_photo.dart';
import '../../../core/widgets/flap_number.dart';
import '../../../core/widgets/focus_ring_ground.dart';
import '../../../core/widgets/image_kind_badge.dart';
import '../../../core/widgets/phone_photo.dart';
import '../../../core/widgets/phone_tabs.dart';
import '../../../core/widgets/room_guessed_strip.dart';
import '../../../core/widgets/room_ranking_list.dart';
import '../../../core/widgets/room_seats.dart';
import '../../../core/widgets/room_status_card.dart';
import '../../../core/widgets/room_waiting_tiles.dart';
import '../../../core/widgets/time_chip.dart';
import '../../../core/storage/image_variant.dart';
import '../../../l10n/app_localizations.dart';
import '../../../l10n/where_card_labels_l10n.dart';
import '../../../l10n/year_slider_labels_l10n.dart';
import '../../guess/guess_providers.dart';
import '../../guess/mobile/mobile_guess_view.dart';
import 'room_game_actions.dart';
import 'room_game_metrics.dart';
import 'room_round_data.dart';
import 'room_round_parts.dart';

/// The phone's page around the map (A13.6): what lies under it.
class RoomPhonePage extends ConsumerWidget {
  const RoomPhonePage({
    super.key,
    required this.stage,
    required this.data,
    required this.actions,
    required this.place,
    required this.tab,
    required this.onTab,
  });

  final RoomPhoneStage stage;
  final RoomRoundData data;
  final RoomGameActions actions;

  /// The place near my pin.
  final String place;

  /// 0 = "When?", 1 = "Where?".
  final int tab;
  final ValueChanged<int> onTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = data;
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(left: 0, right: 0, top: 0, child: _bar(d)),
        ...switch (d) {
          final RoomPlayData p => _play(ref, p),
          final RoomResultData r => _result(r),
        },
      ],
    );
  }

  Widget _bar(RoomRoundData d) => switch (d) {
    final RoomPlayData p => RoomPhoneBar(
      round: p.round,
      roundCount: p.roundCount,
      roundsSemantic: p.roundsSemantic,
      text: '${p.l.roomGuessedCount(p.done, p.people)} ${p.l.roomGuessedWord}',
      textSemantic: p.guessedSemantic,
      clock: TimeChip(
        key: const ValueKey('room-time'),
        text: roomClockText(p.seconds),
        semanticLabel: p.timeSemantic,
        urgent: p.urgent,
      ),
    ),
    final RoomResultData r => RoomPhoneBar(
      round: r.round,
      roundCount: r.roundCount,
      roundsSemantic: r.roundsSemantic,
      clock: r.clock(phone: true),
    ),
  };

  // ---- open round -----------------------------------------------------------

  List<Widget> _play(WidgetRef ref, RoomPlayData d) {
    final column = stage.column;
    return [
      Positioned(
        left: stage.landscape ? stage.insets.left : 0,
        top: stage.top,
        width: stage.landscape
            ? column.left - stage.insets.left
            : stage.window.width,
        height:
            (stage.landscape ? stage.window.height : column.top) - stage.top,
        child: Column(
          children: [
            if (d.lost)
              const RoomConnectionBar(height: AppPageSizes.holesHeight),
            RoomGuessedRow(key: const ValueKey('room-strip'), faces: d.strip),
            Expanded(child: _photo(ref, d)),
          ],
        ),
      ),
      Positioned.fromRect(
        rect: stage.landscape
            ? Rect.fromLTRB(
                column.left,
                column.top,
                stage.window.width,
                stage.window.height,
              )
            : Rect.fromLTRB(
                0,
                column.top,
                stage.window.width,
                stage.window.height,
              ),
        child: const ColoredBox(color: AppColors.dock),
      ),
      ...d.view == RoomStageView.sent ? [_sent(d)] : _controls(d),
    ];
  }

  Widget _photo(WidgetRef ref, RoomPlayData d) {
    final l = d.l;
    final urls = ref.watch(imageUrlBuilderProvider);
    final imageFor = ref.watch(guessImageProviderProvider);
    final real = d.image.kind != 'ai';
    return Stack(
      fit: StackFit.expand,
      children: [
        DevelopingPhoto(
          key: ValueKey('photo-${d.phase.gameNo}-${d.round}'),
          image: imageFor(d.image.urlFor(urls)),
          preview: imageFor(d.image.urlFor(urls, variant: ImageVariant.thumb)),
          builder: (context, shown) => PhonePhoto(
            image: shown,
            imageSize: roomImageSize(d.image),
            labels: roomPhotoLabels(l),
            semanticLabel: l.guessPhotoSemantic,
            topLeft: ImageKindBadge(
              kind: real ? ImageKind.real : ImageKind.ai,
              label: real ? l.guessKindReal : l.guessKindAi,
            ),
          ),
        ),
        Positioned(
          left: AppSpacing.s12,
          bottom: AppSpacing.s12,
          child: RoomLeaveIcon(onPressed: actions.leave),
        ),
      ],
    );
  }

  List<Widget> _controls(RoomPlayData d) {
    final l = d.l;
    final c = stage.column;
    final side = stage.sideInset;
    return [
      Positioned(
        left: c.left + side,
        top: c.top + stage.tabsGap,
        width: c.width - 2 * side,
        child: FocusRingGround(
          child: PhoneTabs(
            semanticLabel: l.guessMobileTabsSemantic,
            selected: tab,
            onChanged: onTab,
            labels: [l.guessMobileTabWhen, l.guessMobileTabWhere],
            semanticValues: [
              l.yearSliderLabels.format(d.year),
              d.pin == null ? l.whereLabels.noPin : place,
            ],
          ),
        ),
      ),
      Positioned.fromRect(
        rect: stage.content,
        child: tab == 0
            ? FocusRingGround(
                child: SingleChildScrollView(
                  child: PhoneYearPanel(
                    metrics: stage.guess,
                    year: d.year,
                    maxYear: d.maxYear,
                    onChanged: actions.setYear,
                    labels: l.yearSliderLabels,
                    flapSemantic: l.guessYearFlapSemantic,
                  ),
                ),
              )
            // The map is drawn over it.
            : Container(
                key: const ValueKey('phone-map-card'),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppRadius.card),
                ),
              ),
      ),
      Positioned(
        left: c.left + side,
        width: c.width - 2 * side,
        bottom: stage.actionBottom,
        height: AppSizes.phoneActionHeight,
        child: FocusRingGround(
          child: AppButton(
            key: const ValueKey('room-submit'),
            label: d.sending ? l.guessSubmitting : l.guessSubmit,
            size: AppButtonSize.heroPhone,
            fontSize: AppSizes.phoneActionText,
            fullWidth: true,
            onPressed: d.draft.canSubmit ? actions.submit : null,
          ),
        ),
      ),
    ];
  }

  /// In the place of the controls, so the photo does not move.
  Widget _sent(RoomPlayData d) {
    final l = d.l;
    final c = stage.column;
    final waiting = d.waiting;
    TextStyle title(double size) =>
        AppPageText.display(size, color: AppColors.onDock);
    return Positioned(
      left: c.left + stage.sideInset,
      top: c.top + AppSpacing.s14,
      width: c.width - 2 * stage.sideInset,
      bottom: AppSpacing.s14 + stage.insets.bottom,
      child: LayoutBuilder(
        builder: (context, box) {
          final rows = (waiting.length / 2).ceil();
          // The words, the gaps and the tiles.
          final needed =
              AppRoomSizes.sentWords +
              AppRoomSizes.waitTile * rows +
              AppRoomSizes.waitGap * (rows - 1);
          final spare = box.maxHeight - needed;
          final board = d.timeUp || spare < AppRoomSizes.sentBoardMin
              ? 0.0
              : math.min(spare - AppSpacing.s16, AppRoomSizes.sentBoardMax);
          final left = spare - (board > 0 ? board + AppSpacing.s16 : 0);
          final tile = left < 0 || waiting.isEmpty
              ? AppRoomSizes.waitTileLow
              : math.min(
                  AppRoomSizes.waitTile + left / rows,
                  AppRoomSizes.waitTileMax,
                );
          return Column(
            key: const ValueKey('sent-card'),
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _sentHead(d, flaps: board == 0),
              if (board > 0) _board(d, board, wide: true),
              const SizedBox(height: AppSpacing.s8),
              if (waiting.isEmpty)
                Text(l.roomResultComing, style: title(26))
              else ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l.roomLeftToGuess('${waiting.length}'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: title(24),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.s8),
                    Text(l.roomAnswerAfter, style: _muted),
                  ],
                ),
                const SizedBox(height: AppSpacing.s8),
                Flexible(
                  child: RoomWaitingTiles(people: waiting, tileHeight: tile),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  static TextStyle get _muted => AppPageText.body(
    15,
    weight: FontWeight.w600,
    height: 1.25,
    color: AppColors.roundDone,
  );

  Widget _board(RoomPlayData d, double height, {bool wide = false}) =>
      FlapBoard(
        expand: wide,
        text: d.sentYear,
        semanticLabel: d.yearSemantic,
        height: height,
        leafAspect: AppRoomSizes.sentFlapAspect,
        animate: false,
      );

  Widget _sentHead(RoomPlayData d, {required bool flaps}) => Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Semantics(
                header: true,
                liveRegion: true,
                child: Text(
                  d.timeUp ? d.l.guessResultTimedOut : d.l.roomSentTitle,
                  style: AppPageText.display(27, color: AppColors.onDock),
                ),
              ),
            ),
            Text(
              d.timeUp ? d.l.roomTimeUpBody : [?d.sentEra, place].join(' · '),
              maxLines: flaps ? 2 : 1,
              overflow: TextOverflow.ellipsis,
              style: _muted,
            ),
          ],
        ),
      ),
      if (flaps && !d.timeUp) ...[
        const SizedBox(width: AppSpacing.s12),
        _board(d, AppRoomSizes.sentFlapPhone),
      ],
    ],
  );

  // ---- result -----------------------------------------------------------------

  List<Widget> _result(RoomResultData d) {
    final l = d.l;
    final landscape = stage.landscape;
    final top = landscape ? stage.top : stage.map.bottom;
    final left = landscape ? stage.column.left : 0.0;
    return [
      Positioned(
        left: left,
        top: top,
        right: 0,
        bottom: 0,
        child: ColoredBox(
          color: AppColors.surface,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _answer(d),
              Center(
                child: SizedBox(
                  width: AppSizes.mobileContentMaxWidth,
                  height: stage.rankList,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      AppSpacing.s8,
                      AppSpacing.s6,
                      AppSpacing.s8 + (landscape ? stage.insets.right : 0),
                      AppSpacing.s6,
                    ),
                    child: RoomRankingList(
                      entries: d.ranking,
                      rowHeight: stage.rankRow,
                      phone: true,
                    ),
                  ),
                ),
              ),
              if (stage.skip)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    AppSpacing.s14,
                    AppSpacing.s8,
                    AppSpacing.s14 + (landscape ? stage.insets.right : 0),
                    0,
                  ),
                  child: RoomActionButton(
                    key: const ValueKey('room-skip'),
                    label: l.roomSkip,
                    onPressed: d.canSkip ? actions.skipResult : null,
                    height: stage.skipHeight,
                    fontSize: landscape ? 25 : 29,
                  ),
                ),
            ],
          ),
        ),
      ),
    ];
  }

  Widget _answer(RoomResultData d) {
    final l = d.l;
    final a = d.answer;
    return Container(
      key: const ValueKey('room-answer'),
      height: AppRoomSizes.answerStrip,
      color: AppColors.dock,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s14),
      child: Row(
        children: [
          RoomThumb(
            image: d.image,
            width: AppRoomSizes.answerStripPhoto,
            height: AppRoomSizes.answerStripPhotoHeight,
          ),
          const SizedBox(width: AppSpacing.s12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (a != null)
                  RoomAnswerEyebrow(
                    answer: a,
                    style: AppPageText.body(
                      13,
                      weight: FontWeight.w600,
                      height: 1.2,
                      color: AppColors.roundDone,
                    ),
                  ),
                RoomAnswerLine(answer: a, large: 25, small: 18),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.s10),
          Semantics(
            liveRegion: true,
            label: '${d.myHeadline}. ${d.myDetail}',
            excludeSemantics: true,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '+${d.points(d.myPoints)}',
                  key: const ValueKey('room-my-points'),
                  style: AppPageText.display(27, color: AppColors.accent),
                ),
                Text(
                  l.roomThisRoundSmall,
                  style: AppPageText.body(
                    13,
                    weight: FontWeight.w600,
                    height: 1.2,
                    color: AppColors.roundDone,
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

/// What lies over the phone's map while guessing: the place and the button
/// that opens or shrinks it.
class RoomPhoneMapFooter extends StatelessWidget {
  const RoomPhoneMapFooter({
    super.key,
    required this.l,
    required this.place,
    required this.open,
    required this.hasPin,
    required this.onOpen,
    required this.onClose,
    this.openFocus,
  });

  final AppLocalizations l;
  final String place;
  final bool open;
  final bool hasPin;
  final VoidCallback onOpen;
  final VoidCallback onClose;
  final FocusNode? openFocus;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PhoneMapFooter(
        placeText: place,
        expanded: open,
        buttonLabel: open ? l.guessMapShrink : l.guessMobileMapExpand,
        focusNode: open ? null : openFocus,
        onPressed: open ? onClose : onOpen,
      ),
      if (open && hasPin) ...[
        const SizedBox(height: AppSpacing.s8),
        PointerInterceptor(
          child: AppButton(
            key: const ValueKey('phone-map-done'),
            label: l.guessMapDone,
            size: AppButtonSize.heroPhone,
            fullWidth: true,
            onPressed: onClose,
          ),
        ),
      ],
    ],
  );
}

/// What lies over the phone's result map: who was closest, and the door.
class RoomPhoneResultOver extends StatelessWidget {
  const RoomPhoneResultOver({
    super.key,
    required this.data,
    required this.maxWidth,
    required this.onLeave,
  });

  final RoomResultData data;
  final double maxWidth;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      Positioned(
        right: AppSpacing.s12,
        // Under the lost connection's bar.
        top: AppSpacing.s12 + (data.lost ? AppPageSizes.holesHeight : 0),
        child: PointerInterceptor(
          child: RoomLeaveIcon(onPressed: onLeave, bordered: true),
        ),
      ),
      Positioned(
        left: AppSpacing.s12,
        bottom: AppSpacing.s12,
        child: RoomClosestBox(data: data, maxWidth: maxWidth, phone: true),
      ),
    ],
  );
}
