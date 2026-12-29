import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/format/score_format.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_page_theme.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_room_theme.dart';
import '../../../core/theme/app_sizes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/film_header.dart';
import '../../../core/widgets/focus_ring_ground.dart';
import '../../../core/widgets/room_podium.dart';
import '../../../core/widgets/room_ranking_list.dart';
import '../../../core/widgets/room_seats.dart';
import '../../../l10n/app_localizations.dart';
import '../../../l10n/game_error_l10n.dart';
import '../../../l10n/room_l10n.dart';
import '../../guess/desktop/desktop_metrics.dart';
import '../room_state.dart';
import 'room_answer_text.dart';
import 'room_game_actions.dart';
import 'room_ranking.dart';
import 'room_round_desktop.dart';
import 'room_titles.dart';

/// The end of a game (A13.6, designs Bitis and TBitis): podium, the rest of
/// the ranking and what can be done next.
class RoomFinish extends StatelessWidget {
  const RoomFinish({
    super.key,
    required this.room,
    required this.phase,
    required this.actions,
  });

  final RoomActive room;
  final FinishedPhase phase;
  final RoomGameActions actions;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final window = MediaQuery.sizeOf(context);
    final page = _Finish(l, lang, room, phase, actions);
    final phone =
        window.width < AppPageSizes.wideBreakpoint ||
        window.height < AppRoomSizes.landscapeBelow;
    return Scaffold(
      backgroundColor: phone ? AppColors.background : AppColors.film,
      body: !phone
          ? page.desktop(window)
          : window.height < AppRoomSizes.landscapeBelow
          ? page.landscape(context)
          : page.phone(context),
    );
  }
}

class _Finish {
  _Finish(this.l, this.lang, this.room, this.phase, this.actions)
    : ranking = finalRanking(room, phase),
      titles = awardTitles(phase);

  final AppLocalizations l;
  final String lang;
  final RoomActive room;
  final FinishedPhase phase;
  final RoomGameActions actions;
  final List<RoomFinal> ranking;
  final Map<int, RoomTitle> titles;

  bool get _lost => room.link == RoomLink.reconnecting;
  BesidePodium get _beside => besidePodium(ranking.length);
  String get _listTitle =>
      _beside == BesidePodium.rounds ? l.roomRounds : l.roomRanking;
  String _points(int n) => formatScore(n, lang);

  String get _headline {
    final first = [
      for (final r in ranking)
        if (r.rank == 1) r.face.name,
    ];
    return switch (first.length) {
      0 => l.roomRanking,
      1 => l.roomWinner(first.single),
      2 => l.roomWinnersTwo(first[0], first[1]),
      _ => l.roomTie,
    };
  }

  String _semantic(RoomFinal r, String? extra) => [
    l.roomFinalSemantic(r.rank, r.face.name, _points(r.total)),
    ?extra,
  ].join(', ');

  String? _note(RoomFinal r) => r.face.left
      ? l.roomGone
      : switch (titles[r.face.seat]) {
          null => null,
          final t => l.roomTitle(t),
        };

  Widget _podium({required bool phone}) => RoomPodium(
    phone: phone,
    places: [
      for (final r in podiumOrder(ranking))
        RoomPodiumPlace(
          seat: r.face.seat,
          rank: r.rank,
          label: '${l.roomPlaceNumber(r.rank)} ${r.face.name}',
          avatarId: r.face.avatarId,
          total: _points(r.total),
          title: switch (titles[r.face.seat]) {
            null => null,
            final t => l.roomTitle(t),
          },
          why: switch (titles[r.face.seat]) {
            null => null,
            final t => l.roomTitleWhy(t),
          },
          gone: r.face.left ? l.roomGone : null,
          semanticLabel: _semantic(r, _note(r)),
        ),
    ],
  );

  List<RoomFinishEntry> get _entries => switch (_beside) {
    BesidePodium.rounds => [for (final r in phase.rounds) _round(r)],
    BesidePodium.everybody => [for (final r in ranking) _person(r)],
    BesidePodium.rest => [for (final r in ranking.skip(3)) _person(r)],
  };

  RoomFinishEntry _person(RoomFinal r) => RoomFinishEntry(
    id: '${r.face.seat}',
    number: r.rank,
    title: r.face.name,
    note: _note(r),
    value: _points(r.total),
    avatarId: r.face.avatarId,
    isMe: r.face.isMe,
    faded: r.face.left,
    semanticLabel: _semantic(r, _note(r)),
  );

  RoomFinishEntry _round(RoomRound r) {
    final names = {for (final p in phase.players) p.seat: p.displayName};
    final winners = roundWinners(r);
    final best = r.results.fold(0, (a, x) => math.max(a, x.roundScore));
    final title = r.answer == null
        ? l.roomNoAnswer
        : RoomAnswerText.of(l, lang, r.answer!).title;
    final note = winners.isEmpty
        ? l.roomNobodyGuessed
        : [for (final s in winners) ?names[s]].join(', ');
    return RoomFinishEntry(
      id: 'round-${r.roundNumber}',
      number: r.roundNumber,
      title: title,
      note: note,
      value: _points(best),
      semanticLabel: '${r.roundNumber}. $title, $note, ${_points(best)}',
    );
  }

  Widget _list({required bool phone, required double minRow}) =>
      RoomFinishList(entries: _entries, minRow: minRow, phone: phone);

  Widget _head(double size, {Color color = AppColors.textPrimary}) => Semantics(
    header: true,
    child: Text(
      _listTitle,
      maxLines: 1,
      style: AppPageText.display(size, color: color),
    ),
  );

  Widget _titleLine(double size) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Semantics(
      header: true,
      liveRegion: true,
      child: Text(
        _headline,
        key: const ValueKey('room-winner'),
        maxLines: 1,
        style: AppPageText.display(size, color: AppColors.onDock),
      ),
    ),
  );

  /// The owner's button, or what the others wait for.
  Widget _next({
    required double height,
    required double fontSize,
    required bool onDark,
  }) {
    if (room.isOwner) {
      return RoomActionButton(
        key: const ValueKey('room-again'),
        label: l.roomPlayAgain,
        onPressed: room.busy == null && !_lost ? actions.playAgain : null,
        height: height,
        fontSize: fontSize,
      );
    }
    final owner = room.players
        .where((p) => p.seat == room.ownerSeat)
        .firstOrNull;
    return Container(
      key: const ValueKey('room-again-wait'),
      constraints: BoxConstraints(minHeight: height),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s14,
        vertical: AppSpacing.s6,
      ),
      decoration: BoxDecoration(
        color: onDark ? AppColors.dock : AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Text(
        owner == null || !owner.connected
            ? l.roomOwnerAway
            : l.roomPlayAgainWait(owner.name),
        textAlign: TextAlign.center,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: AppPageText.body(
          17,
          weight: FontWeight.w600,
          height: 1.25,
          color: onDark ? AppColors.onDock : AppColors.textPrimary,
        ),
      ),
    );
  }

  Widget? get _error => room.actionError == null
      ? null
      : RoomErrorBox(text: l.messageFor(room.actionError!));

  AppButton _button(
    String key,
    String label,
    VoidCallback onPressed, {
    required double height,
    required double fontSize,
    AppButtonVariant variant = AppButtonVariant.surface,
  }) => AppButton(
    key: ValueKey(key),
    label: label,
    variant: variant,
    size: AppButtonSize.page,
    dense: true,
    height: height,
    fontSize: fontSize,
    fullWidth: true,
    onPressed: onPressed,
  );

  // ---- desktop ----------------------------------------------------------------

  Widget desktop(Size window) {
    final m = DesktopGuessMetrics.of(window);
    final low = window.height < AppRoomSizes.lowBelow;
    final gap = m.tier.gap;
    const inset = AppSizes.photoOverlayInset;
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: m.filmWidth,
          child: RoomFilm(
            metrics: m,
            child: ColoredBox(
              color: AppColors.dock,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      inset,
                      inset,
                      inset,
                      AppSpacing.s8,
                    ),
                    child: Row(
                      children: [
                        const FocusRingGround(child: RoomLogoBox()),
                        const SizedBox(width: AppSpacing.s20),
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: _titleLine(AppRoomSizes.finishTitle),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(child: _podium(phone: false)),
                ],
              ),
            ),
          ),
        ),
        if (_lost)
          Positioned(
            left: 0,
            top: 0,
            width: m.filmWidth,
            child: RoomConnectionBar(height: m.photoFrame.top),
          ),
        Positioned(
          right: DesktopGuessMetrics.margin,
          top: DesktopGuessMetrics.margin,
          bottom: DesktopGuessMetrics.margin,
          width: m.sideWidth,
          child: FocusRingGround(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Container(
                    key: const ValueKey('finish-card'),
                    padding: const EdgeInsets.all(AppSpacing.s10),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(AppRadius.card),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.s8,
                          ),
                          child: _head(27),
                        ),
                        const SizedBox(height: AppSpacing.s4),
                        Expanded(
                          child: _list(
                            phone: false,
                            minRow: low
                                ? AppRoomSizes.finishRowPhone
                                : AppRoomSizes.finishRow,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: gap),
                Container(
                  key: const ValueKey('share-card'),
                  padding: EdgeInsets.all(m.tier.darkPadding),
                  decoration: BoxDecoration(
                    color: AppColors.dock,
                    borderRadius: BorderRadius.circular(AppRadius.card),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!low) ...[
                        Text(
                          l.roomShareResult,
                          style: AppPageText.display(
                            27,
                            color: AppColors.onDock,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.s10),
                      ],
                      Row(
                        children: [
                          for (final (i, b) in _shareButtons.indexed) ...[
                            if (i > 0) const SizedBox(width: AppSpacing.s8),
                            Expanded(
                              child: _button(
                                b.$1,
                                b.$2,
                                b.$3,
                                variant: AppButtonVariant.dock,
                                height: AppRoomSizes.finishShare,
                                fontSize: 23,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                SizedBox(height: gap),
                Row(
                  children: [
                    Expanded(
                      flex: 5,
                      child: _button(
                        'room-stories',
                        l.roomStories,
                        actions.openStories,
                        height: AppRoomSizes.finishButton,
                        fontSize: 21,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.s8),
                    Expanded(
                      flex: 4,
                      child: _button(
                        'room-leave',
                        l.roomLeave,
                        actions.leave,
                        height: AppRoomSizes.finishButton,
                        fontSize: 21,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: gap),
                if (_error case final e?) ...[e, SizedBox(height: gap)],
                _next(
                  height: low
                      ? AppRoomSizes.finishMainLow
                      : AppRoomSizes.finishMain,
                  fontSize: low ? 32 : 36,
                  onDark: true,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  List<(String, String, VoidCallback)> get _shareButtons => [
    ('room-copy', l.gameOverCopyText, actions.copyResult),
    ('room-whatsapp', l.roomWhatsAppShort, actions.whatsAppResult),
  ];

  // ---- phone ------------------------------------------------------------------

  Widget _phoneButtons() => Row(
    children: [
      for (final (i, b) in [
        ('room-stories', l.roomStories, actions.openStories),
        ('room-share', l.roomShareResult, actions.openShare),
      ].indexed) ...[
        if (i > 0) const SizedBox(width: AppSpacing.s8),
        Expanded(
          child: _button(
            b.$1,
            b.$2,
            b.$3,
            variant: AppButtonVariant.outlined,
            height: AppRoomSizes.finishButtonPhone,
            fontSize: 18,
          ),
        ),
      ],
    ],
  );

  /// Holes, title, podium and the door on navy.
  Widget _stage(double titleSize) => ColoredBox(
    color: AppColors.dock,
    child: Column(
      children: [
        ColoredBox(
          color: AppColors.film,
          child: _lost
              ? const RoomConnectionBar(height: AppPageSizes.holesHeight)
              : const FilmHoles(),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s8,
            vertical: AppSpacing.s4,
          ),
          child: SizedBox(
            height: AppSizes.minTouchTarget,
            child: Row(
              children: [
                const SizedBox(width: AppSizes.minTouchTarget),
                Expanded(child: Center(child: _titleLine(titleSize))),
                FocusRingGround(child: RoomLeaveIcon(onPressed: actions.leave)),
              ],
            ),
          ),
        ),
        Expanded(child: _podium(phone: true)),
      ],
    ),
  );

  Widget _under({required double bottom, required EdgeInsets sides}) => Padding(
    padding: EdgeInsets.fromLTRB(sides.left, 0, sides.right, bottom),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Container(
            key: const ValueKey('finish-card'),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.s6,
              vertical: AppSpacing.s4,
            ),
            color: AppColors.surface,
            child: _beside != BesidePodium.rounds
                ? _list(phone: true, minRow: AppRoomSizes.finishRowPhone)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(
                          left: AppSpacing.s8,
                          top: AppSpacing.s4,
                        ),
                        child: _head(22),
                      ),
                      Expanded(
                        child: _list(
                          phone: true,
                          minRow: AppRoomSizes.finishRowPhone,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
        const SizedBox(height: AppSpacing.s8),
        _phoneButtons(),
        const SizedBox(height: AppSpacing.s8),
        if (_error case final e?) ...[e, const SizedBox(height: AppSpacing.s8)],
        _next(
          height: AppRoomSizes.finishMainPhone,
          fontSize: 30,
          onDark: false,
        ),
      ],
    ),
  );

  Widget phone(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    final height = MediaQuery.sizeOf(context).height;
    final bottom = AppSizes.phoneActionBottom + insets.bottom;
    // Everything under the podium but the rows.
    final fixed =
        3 * AppSpacing.s8 +
        AppRoomSizes.finishButtonPhone +
        AppRoomSizes.finishMainPhone +
        bottom;
    final rows =
        _entries.length * AppRoomSizes.finishRowPhone +
        AppSpacing.s8 +
        (_beside == BesidePodium.rounds ? AppRoomSizes.rankHeader : 0);
    final room = height - fixed;
    final stage = math.max(
      math.min(
        insets.top +
            AppRoomSizes.finishStagePhone * AppRoomSizes.podiumMaxScalePhone,
        room - rows,
      ),
      room * 0.5,
    );
    return Column(
      children: [
        ColoredBox(
          color: AppColors.film,
          child: SizedBox(height: insets.top, width: double.infinity),
        ),
        SizedBox(
          height: stage - insets.top,
          width: double.infinity,
          child: _stage(AppRoomSizes.finishTitlePhone),
        ),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSizes.mobileContentMaxWidth,
              ),
              child: _under(
                bottom: bottom,
                sides: const EdgeInsets.symmetric(horizontal: AppSpacing.s10),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget landscape(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    return Row(
      children: [
        Expanded(
          flex: 54,
          child: Padding(
            padding: EdgeInsets.only(left: insets.left, top: insets.top),
            child: _stage(30),
          ),
        ),
        Expanded(
          flex: 46,
          child: Padding(
            padding: EdgeInsets.only(top: AppSpacing.s8 + insets.top),
            child: _under(
              bottom: AppSpacing.s8 + insets.bottom,
              sides: EdgeInsets.only(
                left: AppSpacing.s10,
                right: AppSpacing.s10 + insets.right,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
