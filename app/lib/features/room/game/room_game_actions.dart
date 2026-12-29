import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/map/geo_point.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_page_theme.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_room_theme.dart';
import '../../../core/theme/app_sizes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/interactive_surface.dart';
import '../../../l10n/app_localizations.dart';

/// What the controls of the game pages do.
class RoomGameActions {
  const RoomGameActions({
    required this.leave,
    required this.setYear,
    required this.setPin,
    required this.submit,
    required this.skipResult,
    required this.playAgain,
    required this.copyResult,
    required this.whatsAppResult,
    required this.openShare,
    required this.openStories,
  });

  /// Asks first while the game is running.
  final VoidCallback leave;
  final ValueChanged<int> setYear;
  final ValueChanged<GeoPoint> setPin;
  final VoidCallback submit;
  final VoidCallback skipResult;
  final VoidCallback playAgain;
  final VoidCallback copyResult;
  final VoidCallback whatsAppResult;

  /// The phone's window with the two above.
  final VoidCallback openShare;
  final VoidCallback openStories;
}

/// White door button; leaves the room.
class RoomLeaveIcon extends StatelessWidget {
  const RoomLeaveIcon({
    super.key,
    required this.onPressed,
    this.size = AppSizes.minTouchTarget,
    this.bordered = false,
  });

  final VoidCallback onPressed;
  final double size;

  /// Over the map: a dark edge.
  final bool bordered;

  @override
  Widget build(BuildContext context) {
    final label = AppLocalizations.of(context).roomLeave;
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: InteractiveSurface(
        key: const ValueKey('room-game-leave'),
        semanticLabel: label,
        onTap: onPressed,
        radius: AppRadius.card,
        builder: (context, hovered) => Container(
          width: size,
          height: size,
          alignment: Alignment.center,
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
          child: const Icon(
            LucideIcons.logOut,
            size: AppSizes.photoControlIcon,
            color: AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}

/// Yellow bar while the connection is lost: what is shown may be old.
class RoomConnectionBar extends StatelessWidget {
  const RoomConnectionBar({super.key, required this.height});

  final double height;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      key: const ValueKey('room-reconnecting'),
      height: height,
      width: double.infinity,
      alignment: Alignment.center,
      color: AppColors.accent,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          AppLocalizations.of(context).roomReconnecting,
          style: AppPageText.body(
            16,
            weight: FontWeight.w700,
            height: 1.2,
            color: AppColors.onAccent,
          ),
        ),
      ),
    ),
  );
}

/// Why the last action did not work.
class RoomErrorBox extends StatelessWidget {
  const RoomErrorBox({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      key: const ValueKey('room-game-error'),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s12,
        vertical: AppSpacing.s8,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          width: AppRoomSizes.pinLabelBorder,
          color: AppColors.danger,
        ),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: AppPageText.body(
          15,
          weight: FontWeight.w600,
          color: AppColors.danger,
        ),
      ),
    ),
  );
}

/// "0:07".
String roomClockText(int seconds) =>
    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
