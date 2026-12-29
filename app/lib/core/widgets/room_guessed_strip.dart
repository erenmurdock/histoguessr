import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_page_theme.dart';
import '../theme/app_radius.dart';
import '../theme/app_room_theme.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import 'avatar_image.dart';

/// Somebody in the strip over the photo.
class RoomGuessFace {
  const RoomGuessFace({
    required this.seat,
    required this.avatarId,
    required this.guessed,
    required this.connected,
    required this.semanticLabel,
  });

  final int seat;
  final int avatarId;
  final bool guessed;
  final bool connected;

  /// "Mert: thinking".
  final String semanticLabel;
}

const _grey = ColorFilter.matrix([
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0, 0, 0, 1, 0, //
]);

/// A round avatar with a yellow ring and a check once its owner has guessed;
/// grey before that; with a small mark while without a connection (A13.6).
class RoomGuessAvatar extends StatelessWidget {
  const RoomGuessAvatar({
    super.key,
    required this.face,
    required this.size,
    this.phone = false,
  });

  final RoomGuessFace face;

  /// With the ring.
  final double size;
  final bool phone;

  @override
  Widget build(BuildContext context) {
    final ring = face.guessed
        ? AppRoomSizes.faceRing
        : AppRoomSizes.faceRingIdle;
    Widget avatar = AvatarImage(
      avatarId: face.avatarId,
      size: size - 2 * ring,
      ground: AppColors.roundDone,
    );
    if (!face.guessed) {
      avatar = Opacity(
        opacity: face.connected
            ? AppRoomSizes.faceIdleOpacity
            : AppRoomSizes.offlineOpacity,
        child: ColorFiltered(colorFilter: _grey, child: avatar),
      );
    } else if (!face.connected) {
      avatar = Opacity(opacity: AppRoomSizes.offlineOpacity, child: avatar);
    }
    final mark = math.min(
      phone ? AppRoomSizes.faceMarkPhone : AppRoomSizes.faceMark,
      size * 0.55,
    );
    return Semantics(
      container: true,
      label: face.semanticLabel,
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              padding: EdgeInsets.all(ring),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: face.guessed ? AppColors.accent : AppColors.tileBorder,
              ),
              child: ClipOval(
                child: ColoredBox(color: AppColors.surface, child: avatar),
              ),
            ),
            if (face.guessed || !face.connected)
              Positioned(
                right: -AppRoomSizes.faceMarkOut,
                bottom: -AppRoomSizes.faceMarkOut,
                child: Container(
                  width: mark,
                  height: mark,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: face.guessed ? AppColors.accent : AppColors.surface,
                    border: Border.all(
                      width: AppSizes.borderWidth,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  child: Icon(
                    face.guessed ? LucideIcons.check : LucideIcons.wifiOff,
                    size: mark * 0.62,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Desktop (A13.6, design Oyun): "3 / 8 guessed" and everybody's avatar in a
/// white box over the photo. At most [maxWidth] wide: the avatars get
/// smaller, then stand in two rows.
class RoomGuessedStrip extends StatelessWidget {
  const RoomGuessedStrip({
    super.key,
    required this.faces,
    required this.count,
    required this.word,
    required this.semanticLabel,
    required this.maxWidth,
  });

  final List<RoomGuessFace> faces;

  /// "3 / 8".
  final String count;

  /// "guessed", under the count.
  final String word;
  final String semanticLabel;
  final double maxWidth;

  static const _padding = EdgeInsets.fromLTRB(
    AppSpacing.s12,
    AppSpacing.s6,
    AppSpacing.s14,
    AppSpacing.s6,
  );

  @override
  Widget build(BuildContext context) {
    const gap = AppRoomSizes.faceGap;
    final room =
        maxWidth -
        _padding.horizontal -
        AppRoomSizes.stripWords -
        AppSpacing.s10;
    double width(int n, double size) => n * size + (n - 1) * gap;
    var size = AppRoomSizes.face;
    var columns = faces.length;
    if (width(columns, size) > room) size = AppRoomSizes.faceSmall;
    if (width(columns, size) > room) columns = (columns / 2).ceil();
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: semanticLabel,
      child: Container(
        constraints: const BoxConstraints(minHeight: AppRoomSizes.strip),
        padding: _padding,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: SizedBox(
                width: AppRoomSizes.stripWords,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(count, style: AppPageText.display(24)),
                      Text(
                        word,
                        style: AppPageText.body(
                          13,
                          weight: FontWeight.w600,
                          height: 1.1,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.s10),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < faces.length; i += columns) ...[
                  if (i > 0) const SizedBox(height: gap),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final (n, f)
                          in faces.skip(i).take(columns).indexed) ...[
                        if (n > 0) const SizedBox(width: gap),
                        RoomGuessAvatar(face: f, size: size),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Phone (design TOyun): the avatars in one row on film; the count stands in
/// the bar above.
class RoomGuessedRow extends StatelessWidget {
  const RoomGuessedRow({super.key, required this.faces});

  final List<RoomGuessFace> faces;

  @override
  Widget build(BuildContext context) => Container(
    height: AppRoomSizes.stripPhone,
    color: AppColors.film,
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12),
    child: LayoutBuilder(
      builder: (context, box) {
        const gap = AppRoomSizes.faceGapPhone;
        final n = math.max(1, faces.length);
        final size = math.min(
          AppRoomSizes.facePhone,
          (box.maxWidth - (n - 1) * gap) / n,
        );
        final crowded = n > 6;
        return Row(
          mainAxisAlignment: crowded
              ? MainAxisAlignment.spaceBetween
              : MainAxisAlignment.center,
          children: [
            for (final (i, f) in faces.indexed) ...[
              if (i > 0 && !crowded) const SizedBox(width: AppSpacing.s12),
              RoomGuessAvatar(face: f, size: size, phone: true),
            ],
          ],
        );
      },
    ),
  );
}
