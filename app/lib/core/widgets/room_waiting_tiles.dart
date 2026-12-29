import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_page_theme.dart';
import '../theme/app_radius.dart';
import '../theme/app_room_theme.dart';
import '../theme/app_spacing.dart';
import 'avatar_image.dart';

/// Somebody the others still wait for.
typedef RoomWaitingPerson = ({
  int seat,
  int avatarId,
  String name,
  String status,
  bool connected,
});

/// Who has not guessed yet, two in a row (A13.6, design Bekle). Give it the
/// height it may use: more rows scroll inside.
class RoomWaitingTiles extends StatelessWidget {
  const RoomWaitingTiles({
    super.key,
    required this.people,
    required this.tileHeight,
  });

  final List<RoomWaitingPerson> people;
  final double tileHeight;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(
      children: [
        for (var i = 0; i < people.length; i += 2) ...[
          if (i > 0) const SizedBox(height: AppRoomSizes.waitGap),
          SizedBox(
            height: tileHeight,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _tile(people[i])),
                if (i + 1 < people.length) ...[
                  const SizedBox(width: AppSpacing.s10),
                  Expanded(child: _tile(people[i + 1])),
                ],
              ],
            ),
          ),
        ],
      ],
    ),
  );

  Widget _tile(RoomWaitingPerson p) {
    final low = tileHeight < AppRoomSizes.waitTile;
    return Semantics(
      key: ValueKey('waiting-${p.seat}'),
      container: true,
      excludeSemantics: true,
      label: '${p.name}: ${p.status}',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s10),
        decoration: BoxDecoration(
          color: AppColors.dockRaised,
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: Row(
          children: [
            Opacity(
              opacity: p.connected ? 1 : AppRoomSizes.offlineOpacity,
              child: AvatarImage(
                avatarId: p.avatarId,
                size: low
                    ? AppRoomSizes.waitAvatarLow
                    : AppRoomSizes.waitAvatar,
                ground: AppColors.roundDone,
              ),
            ),
            const SizedBox(width: AppSpacing.s10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppPageText.display(
                      low ? 18 : 22,
                      color: AppColors.onDock,
                    ),
                  ),
                  Text(
                    p.status,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppPageText.body(
                      low ? 13 : 14,
                      weight: FontWeight.w600,
                      height: 1.2,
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
