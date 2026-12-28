import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../profile/avatars.dart';
import '../theme/app_colors.dart';
import '../theme/app_page_theme.dart';
import '../theme/app_radius.dart';
import '../theme/app_room_theme.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import 'dashed_border.dart';
import 'focus_ring_ground.dart';
import 'interactive_surface.dart';

/// Grounds behind the avatars, by seat.
Color roomSeatGround(int seat) => const [
  AppColors.track,
  AppColors.roundDone,
  AppColors.dockRaised,
  AppColors.roundDone,
  AppColors.track,
  AppColors.roundDone,
  AppColors.track,
  AppColors.dockRaised,
  AppColors.roundDone,
  AppColors.track,
][(seat - 1) % 10];

/// The cut-out avatar standing on the lower edge of its box, cropped there.
/// Takes the size it is given; decorative.
class StandingAvatar extends StatelessWidget {
  const StandingAvatar({
    super.key,
    required this.avatarId,
    required this.ground,
    this.phone = false,
    this.alignment = Alignment.bottomCenter,
    this.opacity = 1,
  });

  final int avatarId;
  final Color ground;
  final bool phone;
  final Alignment alignment;
  final double opacity;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ClipRect(
      child: ColoredBox(
        color: ground,
        child: Stack(
          children: [
            Positioned(
              left: -AppRoomSizes.avatarOverlap,
              right: -AppRoomSizes.avatarOverlap,
              top: phone ? AppRoomSizes.avatarTopPhone : AppRoomSizes.avatarTop,
              bottom: -(phone
                  ? AppRoomSizes.avatarDropPhone
                  : AppRoomSizes.avatarDrop),
              child: Image.asset(
                avatarAsset(avatarId, AvatarVariant.chest512),
                fit: BoxFit.contain,
                alignment: alignment,
                filterQuality: FilterQuality.medium,
                gaplessPlayback: true,
                opacity: opacity < 1 ? AlwaysStoppedAnimation(opacity) : null,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// What a tap on a [RoomPlayerCard] does (drawn as a small mark).
enum RoomCardAction { remove, edit }

/// One player in the lobby (A13.5): the avatar on its ground, below it name,
/// state and the "ready" check. The whole card is the button of [action].
class RoomPlayerCard extends StatelessWidget {
  const RoomPlayerCard({
    super.key,
    required this.seat,
    required this.name,
    required this.status,
    required this.avatarId,
    required this.ready,
    required this.owner,
    required this.connected,
    required this.semanticLabel,
    this.phone = false,
    this.action,
    this.onTap,
  });

  final int seat;
  final String name;
  final String status;
  final int avatarId;
  final bool ready;

  /// Yellow edge.
  final bool owner;
  final bool connected;

  /// Name, state and what a tap does.
  final String semanticLabel;
  final bool phone;
  final RoomCardAction? action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tap = onTap;
    if (tap == null) {
      return Semantics(
        container: true,
        excludeSemantics: true,
        label: semanticLabel,
        child: _card(false),
      );
    }
    return InteractiveSurface(
      semanticLabel: semanticLabel,
      onTap: tap,
      fill: true,
      radius: AppRadius.card,
      builder: (context, hovered) => _card(hovered),
    );
  }

  Widget _card(bool hovered) {
    final frame = phone ? AppRoomSizes.seatFramePhone : AppRoomSizes.seatFrame;
    final check = ready ? _Check(phone: phone) : null;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          width: frame,
          color: owner
              ? AppColors.accent
              : hovered
              ? AppColors.onDockMuted
              : AppColors.surface,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                StandingAvatar(
                  avatarId: avatarId,
                  ground: roomSeatGround(seat),
                  phone: phone,
                  opacity: connected ? 1 : AppRoomSizes.offlineOpacity,
                ),
                if (action case final a?)
                  Positioned(
                    left: AppSpacing.s4,
                    top: AppSpacing.s4,
                    child: _Mark(action: a, phone: phone),
                  ),
                if (phone && check != null)
                  Positioned(
                    right: AppSpacing.s4,
                    top: AppSpacing.s4,
                    child: check,
                  ),
              ],
            ),
          ),
          Padding(
            padding: phone
                ? const EdgeInsets.fromLTRB(
                    AppRoomSizes.seatTextEdge,
                    AppSpacing.s4,
                    AppRoomSizes.seatTextEdge,
                    AppSpacing.s6,
                  )
                : const EdgeInsets.fromLTRB(
                    AppSpacing.s10,
                    AppSpacing.s6,
                    AppSpacing.s10,
                    AppSpacing.s8,
                  ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: phone
                        ? CrossAxisAlignment.center
                        : CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppPageText.display(
                          !phone
                              ? 23
                              : name.length > AppRoomSizes.longName
                              ? 15
                              : 17,
                        ),
                      ),
                      _status(),
                    ],
                  ),
                ),
                if (!phone && check != null) ...[
                  const SizedBox(width: AppSpacing.s6),
                  check,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _status() {
    final text = Text(
      status,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppPageText.body(
        phone ? 13 : 14,
        weight: FontWeight.w600,
        height: 1.2,
        color: AppColors.textSecondary,
      ),
    );
    // Whole words even on the narrowest phone.
    return phone ? FittedBox(fit: BoxFit.scaleDown, child: text) : text;
  }
}

class _Check extends StatelessWidget {
  const _Check({required this.phone});

  final bool phone;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('ready-check'),
    width: phone ? AppRoomSizes.checkPhone : AppRoomSizes.check,
    height: phone ? AppRoomSizes.checkPhone : AppRoomSizes.check,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: AppColors.accent,
      borderRadius: BorderRadius.circular(AppRadius.small),
    ),
    child: Icon(
      LucideIcons.check,
      size: phone ? AppSpacing.s16 : AppSpacing.s22,
      color: AppColors.onAccent,
    ),
  );
}

class _Mark extends StatelessWidget {
  const _Mark({required this.action, required this.phone});

  final RoomCardAction action;
  final bool phone;

  @override
  Widget build(BuildContext context) => Container(
    width: phone ? AppRoomSizes.markPhone : AppRoomSizes.mark,
    height: phone ? AppRoomSizes.markPhone : AppRoomSizes.mark,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: AppColors.film,
      borderRadius: BorderRadius.circular(AppRadius.small),
    ),
    child: Icon(
      switch (action) {
        RoomCardAction.remove => LucideIcons.x,
        RoomCardAction.edit => LucideIcons.pencil,
      },
      size: phone ? AppSpacing.s14 : AppSpacing.s16,
      color: AppColors.onDock,
    ),
  );
}

/// A free seat: dashed, a tap calls somebody ([onTap] copies the link).
class RoomEmptySeat extends StatelessWidget {
  const RoomEmptySeat({
    super.key,
    required this.label,
    required this.semanticLabel,
    required this.onTap,
    this.phone = false,
  });

  final String label;
  final String semanticLabel;

  /// Null while the connection is lost.
  final VoidCallback? onTap;
  final bool phone;

  @override
  Widget build(BuildContext context) => InteractiveSurface(
    semanticLabel: semanticLabel,
    onTap: onTap,
    fill: true,
    radius: AppRadius.card,
    dimWhenDisabled: false,
    builder: (context, hovered) => ColoredBox(
      color: AppColors.film,
      child: DashedBorder(
        color: hovered ? AppColors.onDockMuted : AppColors.track,
        radius: AppRadius.card,
        strokeWidth: phone ? AppRoomSizes.seatDashPhone : AppRoomSizes.seatDash,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              LucideIcons.plus,
              size: phone ? AppRoomSizes.plusPhone : AppRoomSizes.plus,
              color: AppColors.roundDone,
            ),
            SizedBox(height: phone ? AppSpacing.s4 : AppSpacing.s8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s6),
              child: Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppPageText.body(
                  phone ? 15 : 17,
                  weight: FontWeight.w600,
                  color: AppColors.roundDone,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The ten seats in equal rows that share the height; [last] (phone: the
/// settings) takes the other half of a half-full last row.
class RoomSeatGrid extends StatelessWidget {
  const RoomSeatGrid({
    super.key,
    required this.children,
    required this.columns,
    required this.minRowHeight,
    required this.gap,
    this.last,
  });

  final List<Widget> children;
  final int columns;
  final double minRowHeight;
  final double gap;
  final Widget? last;

  Widget _row(List<Widget> cells) => Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, cell) in cells.indexed) ...[
        if (i > 0) SizedBox(width: gap),
        Expanded(child: cell),
      ],
    ],
  );

  @override
  Widget build(BuildContext context) {
    final rows = [
      for (var i = 0; i < children.length; i += columns)
        children.sublist(
          i,
          i + columns > children.length ? children.length : i + columns,
        ),
    ];
    return FocusRingGround(
      child: Column(
        children: [
          for (final (r, cells) in rows.indexed) ...[
            if (r > 0) SizedBox(height: gap),
            Expanded(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: minRowHeight),
                child: cells.length * 2 == columns && last != null
                    ? _row([_row(cells), last!])
                    : _row(cells),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The yellow (or, once pressed, outlined) button at the end of the lobby,
/// with an optional second line.
class RoomActionButton extends StatelessWidget {
  const RoomActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    required this.height,
    required this.fontSize,
    this.note,
    this.outlined = false,
  });

  final String label;
  final String? note;
  final VoidCallback? onPressed;
  final double height;
  final double fontSize;
  final bool outlined;

  @override
  Widget build(BuildContext context) => FocusRingGround(
    child: InteractiveSurface(
      semanticLabel: note == null ? label : '$label. $note',
      onTap: onPressed,
      radius: AppRadius.button,
      dimWhenDisabled: false,
      builder: (context, hovered) {
        final (Color ground, Color ink) = onPressed == null
            ? (AppColors.dockRaised, AppColors.roundDone)
            : outlined
            ? (hovered ? AppColors.dock : AppColors.film, AppColors.onDock)
            : (
                hovered ? AppColors.accentLight : AppColors.accent,
                AppColors.onAccent,
              );
        return Container(
          width: double.infinity,
          constraints: BoxConstraints(
            minHeight: height < AppSizes.minTouchTarget
                ? AppSizes.minTouchTarget
                : height,
          ),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12),
          decoration: BoxDecoration(
            color: ground,
            borderRadius: BorderRadius.circular(AppRadius.button),
            border: outlined && onPressed != null
                ? Border.all(
                    width: AppPageSizes.outlineWidth,
                    color: AppColors.onDock,
                  )
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: AppPageText.display(fontSize, height: 1, color: ink),
                ),
              ),
              if (note case final n?) ...[
                const SizedBox(height: AppSpacing.s4),
                Text(
                  n,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppPageText.body(
                    15,
                    weight: FontWeight.w600,
                    height: 1.1,
                    color: ink,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    ),
  );
}
