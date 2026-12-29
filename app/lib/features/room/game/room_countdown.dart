import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_page_theme.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_room_theme.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/film_header.dart';
import '../../../core/widgets/focus_ring_ground.dart';
import '../../../core/widgets/room_seats.dart';
import '../../../l10n/app_localizations.dart';
import '../room_state.dart';
import 'room_game_actions.dart';
import 'room_ranking.dart';

/// "Get ready!" before the first photo (A13.6, design Geri).
class RoomCountdown extends StatelessWidget {
  const RoomCountdown({
    super.key,
    required this.room,
    required this.phase,
    required this.onLeave,
  });

  final RoomActive room;
  final CountdownPhase phase;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final window = MediaQuery.sizeOf(context);
    final landscape = window.height < AppRoomSizes.landscapeBelow;
    final lost = room.link == RoomLink.reconnecting;
    final faces = [
      for (final f in roomFaces(room, phase).values)
        if (!f.left) f,
    ];
    final view = _Countdown(
      l: l,
      seconds: math.max(1, room.secondsLeft ?? 1),
      photos: phase.roundCount,
      limit: room.settings.roundTimeLimitSeconds,
      faces: faces,
    );
    return Scaffold(
      backgroundColor: AppColors.film,
      body: SafeArea(
        child: FocusRingGround(
          child: Stack(
            fit: StackFit.expand,
            children: [
              Column(
                children: [
                  if (lost)
                    const RoomConnectionBar(height: AppPageSizes.holesHeight)
                  else
                    const FilmHoles(),
                  Expanded(
                    child: landscape
                        ? view.landscape()
                        : isPhonePage(context)
                        ? view.phone()
                        : view.wide(),
                  ),
                  const FilmHoles(),
                ],
              ),
              Positioned(
                right: AppSpacing.s16,
                top: AppPageSizes.holesHeight + AppSpacing.s4,
                child: RoomLeaveIcon(onPressed: onLeave),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Countdown {
  const _Countdown({
    required this.l,
    required this.seconds,
    required this.photos,
    required this.limit,
    required this.faces,
  });

  final AppLocalizations l;
  final int seconds;
  final int photos;
  final int limit;
  final List<RoomFace> faces;

  (int, String) get _time => limit < 60
      ? (limit, l.roomCountSeconds)
      : (limit ~/ 60, l.roomCountMinutes(limit ~/ 60));

  Widget wide() => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppRoomSizes.countSide,
      AppSpacing.s10,
      AppRoomSizes.countSide,
      AppSpacing.s12,
    ),
    child: LayoutBuilder(
      builder: (context, box) {
        final perRow =
            (box.maxWidth + AppSpacing.s12) / faces.length - AppSpacing.s12 <
                AppRoomSizes.countCardMinWidth
            ? (faces.length / 2).ceil()
            : faces.length;
        final rows = perRow == faces.length ? 1 : 2;
        final card = math.max(
          AppRoomSizes.countCardMin,
          box.maxHeight * AppRoomSizes.countCardShare / (rows == 1 ? 1 : 1.4),
        );
        final cards = rows * card + (rows - 1) * AppSpacing.s12;
        final height = math.min(
          AppRoomSizes.countBoardMax,
          box.maxHeight - cards - 2 * AppSpacing.s20,
        );
        // Everything beside the board keeps its proportion to it.
        final s = height / AppRoomSizes.countBoard;
        return Column(
          children: [
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        _title(AppRoomSizes.countTitle * s),
                        SizedBox(height: AppSpacing.s12 * s),
                        _first(math.max(18, 28 * s)),
                      ],
                    ),
                  ),
                  SizedBox(width: AppRoomSizes.countGap * s),
                  _board(height),
                  SizedBox(width: AppRoomSizes.countGap * s),
                  Expanded(child: _facts(s)),
                ],
              ),
            ),
            SizedBox(height: cards, child: _cards(perRow, AppSpacing.s12, 19)),
          ],
        );
      },
    ),
  );

  Widget phone() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppPageSizes.sidePhone),
    child: LayoutBuilder(
      builder: (context, box) {
        final board = math.min(AppRoomSizes.countBoard, box.maxHeight * 0.36);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: AppSpacing.s56),
            _title(72, align: Alignment.center),
            const SizedBox(height: AppSpacing.s16),
            Center(child: _board(board)),
            const SizedBox(height: AppSpacing.s16),
            _summary(),
            const SizedBox(height: AppSpacing.s16),
            Expanded(child: _cards(_phoneColumns, AppSpacing.s8, 17)),
            const SizedBox(height: AppSpacing.s12),
          ],
        );
      },
    ),
  );

  Widget landscape() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppPageSizes.sidePhone),
    child: LayoutBuilder(
      builder: (context, box) => Row(
        children: [
          SizedBox(
            width: box.maxWidth * 0.42,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _title(48, align: Alignment.center),
                const SizedBox(height: AppSpacing.s10),
                _board(box.maxHeight * 0.52),
                const SizedBox(height: AppSpacing.s10),
                _summary(),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.s16),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(
                top: AppSpacing.s56,
                bottom: AppSpacing.s8,
              ),
              child: _cards(
                faces.length <= 4 ? faces.length : (faces.length / 2).ceil(),
                AppSpacing.s8,
                16,
              ),
            ),
          ),
        ],
      ),
    ),
  );

  int get _phoneColumns => faces.length <= 4
      ? 2
      : faces.length <= 6
      ? 3
      : 5;

  Widget _title(double size, {Alignment align = Alignment.centerRight}) =>
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: align,
        child: Semantics(
          header: true,
          child: Text(
            l.roomGetReady,
            maxLines: 1,
            style: AppPageText.display(
              size,
              color: AppColors.onDock,
              height: 1,
            ),
          ),
        ),
      );

  Widget _first(double size) => Text(
    l.roomFirstPhoto,
    style: AppPageText.body(
      size,
      weight: FontWeight.w600,
      height: 1.2,
      color: AppColors.roundDone,
    ),
  );

  /// One white leaf with the number; the number fills its height.
  Widget _board(double height) => Semantics(
    liveRegion: true,
    label: '$seconds',
    excludeSemantics: true,
    child: Container(
      key: const ValueKey('room-count-board'),
      width: height * AppRoomSizes.countBoardAspect,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.flap,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            height: math.max(
              2,
              AppRoomSizes.countSplit * height / AppRoomSizes.countBoard,
            ),
            color: AppColors.flapSplit,
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '$seconds',
              style: AppPageText.display(
                height,
                color: AppColors.flapText,
                height: 1,
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _facts(double s) {
    // One column for the words, also beside two digits.
    final column = [photos, _time.$1, faces.length].any((n) => n > 9)
        ? AppRoomSizes.countNumber
        : AppSpacing.s80;
    Widget fact(int number, String word) => Semantics(
      label: '$number $word',
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(minWidth: column * s),
              child: Text(
                '$number',
                style: AppPageText.display(
                  AppRoomSizes.countNumber * s,
                  color: AppColors.accent,
                  height: 1,
                ),
              ),
            ),
            SizedBox(width: AppSpacing.s12 * s),
            Text(
              word,
              style: AppPageText.body(
                AppRoomSizes.countWord * s,
                weight: FontWeight.w600,
                height: 1.1,
                color: AppColors.onDock,
              ),
            ),
          ],
        ),
      ),
    );
    final (time, word) = _time;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        fact(photos, l.roomCountPhotos(photos)),
        SizedBox(height: AppSpacing.s14 * s),
        fact(time, word),
        SizedBox(height: AppSpacing.s14 * s),
        fact(faces.length, l.roomCountPlayers(faces.length)),
      ],
    );
  }

  /// The same in one line.
  Widget _summary() {
    final (time, word) = _time;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        [
          '$photos ${l.roomCountPhotos(photos)}',
          '$time $word',
          '${faces.length} ${l.roomCountPlayers(faces.length)}',
        ].join(' · '),
        style: AppPageText.body(
          18,
          weight: FontWeight.w600,
          color: AppColors.roundDone,
        ),
      ),
    );
  }

  Widget _cards(int perRow, double gap, double nameSize) {
    return LayoutBuilder(
      builder: (context, box) {
        final width = math.min(
          AppRoomSizes.countCardMaxWidth,
          (box.maxWidth - (perRow - 1) * gap) / perRow,
        );
        return Column(
          children: [
            for (var i = 0; i < faces.length; i += perRow) ...[
              if (i > 0) SizedBox(height: gap),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (n, f)
                        in faces.skip(i).take(perRow).indexed) ...[
                      if (n > 0) SizedBox(width: gap),
                      SizedBox(width: width, child: _card(f, nameSize)),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _card(RoomFace f, double nameSize) => Semantics(
    key: ValueKey('count-card-${f.seat}'),
    container: true,
    excludeSemantics: true,
    label: f.connected
        ? f.name
        : l.roomFaceSemantic(f.name, l.roomNoConnection),
    child: Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          width: AppRoomSizes.seatFrame,
          color: f.isMe ? AppColors.accent : AppColors.surface,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: StandingAvatar(
              avatarId: f.avatarId,
              ground: roomSeatGround(f.seat),
              phone: true,
              opacity: f.connected ? 1 : AppRoomSizes.offlineOpacity,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.s4,
              vertical: AppSpacing.s6,
            ),
            child: Text(
              f.name,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppPageText.display(nameSize, height: 1.2),
            ),
          ),
        ],
      ),
    ),
  );
}
