import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/navigation/open_home.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_page_theme.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_room_theme.dart';
import '../../core/theme/app_sizes.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/brand_logo.dart';
import '../../core/widgets/film_header.dart';
import '../../core/widgets/focus_ring_ground.dart';
import '../../core/widgets/interactive_surface.dart';
import '../../core/widgets/qr_code_box.dart';
import '../../core/widgets/room_code_board.dart';
import '../../core/widgets/room_seats.dart';
import '../../core/widgets/room_settings_card.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/game_error_l10n.dart';
import '../../l10n/play_setup_l10n.dart';
import '../../l10n/room_l10n.dart';
import 'room_link.dart';
import 'room_state.dart';

/// What the lobby's controls do.
class LobbyActions {
  const LobbyActions({
    required this.leave,
    required this.copyLink,
    required this.whatsApp,
    required this.showQr,
    required this.changeSettings,
    required this.start,
    required this.setReady,
    required this.kick,
    required this.editMe,
  });

  final VoidCallback leave;
  final VoidCallback copyLink;
  final VoidCallback whatsApp;
  final VoidCallback showQr;
  final VoidCallback changeSettings;
  final VoidCallback start;
  final ValueChanged<bool> setReady;
  final ValueChanged<RoomPlayer> kick;
  final VoidCallback editMe;
}

/// The lobby (A13.5, designs Main and TLobi): ten seats, the code, the
/// settings and the button, filling the window. Null [room] = the empty
/// frame while entering.
class RoomLobby extends ConsumerWidget {
  const RoomLobby({
    super.key,
    required this.code,
    required this.actions,
    this.room,
    this.reconnecting = false,
  });

  final String code;
  final RoomActive? room;
  final LobbyActions? actions;
  final bool reconnecting;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = _Lobby(
      context: context,
      l: AppLocalizations.of(context),
      code: code,
      room: room,
      actions: reconnecting ? null : actions,
      leave: actions?.leave,
      reconnecting: reconnecting,
      base: ref.watch(roomLinkBaseProvider),
      openHome: ref.read(openHomeProvider),
    );
    return Scaffold(
      backgroundColor: AppColors.film,
      body: SafeArea(child: FocusRingGround(child: view.build())),
    );
  }
}

class _Lobby {
  _Lobby({
    required this.context,
    required this.l,
    required this.code,
    required this.room,
    required this.actions,
    required this.leave,
    required this.reconnecting,
    required this.base,
    required this.openHome,
  });

  final BuildContext context;
  final AppLocalizations l;
  final String code;
  final RoomActive? room;

  /// Null while nothing can be done (entering, connection lost).
  final LobbyActions? actions;
  final VoidCallback? leave;
  final bool reconnecting;
  final Uri base;
  final VoidCallback openHome;

  late final Size window = MediaQuery.sizeOf(context);
  late final List<RoomPlayer> players = room?.players ?? const [];
  late final int max = room?.maxPlayers ?? AppRoomSizes.seats;
  late final int readyCount = players.where((p) => p.ready || p.isOwner).length;
  late final bool low = window.height < AppRoomSizes.lowBelow;
  late final bool tall = window.height >= AppRoomSizes.tallFrom;

  Widget build() {
    if (window.height < AppRoomSizes.landscapeBelow) return _landscape();
    return isPhonePage(context) ? _phone() : _wide();
  }

  // ---- layouts --------------------------------------------------------------

  Widget _wide() {
    final narrow = window.width < AppRoomSizes.sideNarrowBelow;
    return FillOrScroll(
      child: Padding(
        padding: const EdgeInsets.only(right: AppSpacing.s18),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.s8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (reconnecting)
                      _connectionBar(AppPageSizes.holesHeight)
                    else
                      const FilmHoles(),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.s18,
                          AppSpacing.s8,
                          0,
                          AppSpacing.s8,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _topRow(narrow),
                            const SizedBox(height: AppSpacing.s12),
                            Expanded(
                              child: _seats(
                                columns: 5,
                                small: narrow,
                                minRow: AppRoomSizes.seatMin,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const FilmHoles(),
                  ],
                ),
              ),
            ),
            const SizedBox(width: AppRoomSizes.gap),
            SizedBox(
              width: narrow ? AppRoomSizes.sideNarrow : AppRoomSizes.side,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.s18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _codeCard(narrow),
                    const SizedBox(height: AppSpacing.s12),
                    Expanded(child: _settings()),
                    const SizedBox(height: AppSpacing.s12),
                    ..._error(),
                    _mainButton(
                      low
                          ? AppRoomSizes.startLow
                          : tall
                          ? AppRoomSizes.startTall
                          : AppRoomSizes.start,
                      low ? 32 : 36,
                      note: true,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _phone() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _phoneBar(),
      if (reconnecting) _connectionBar(AppSizes.minTouchTarget),
      Expanded(
        child: FillOrScroll(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ColoredBox(
                color: AppColors.surface,
                child: PageFrame(
                  top: AppSpacing.s12,
                  bottom: AppSpacing.s14,
                  child: _phoneCode(),
                ),
              ),
              Expanded(
                child: PageFrame(
                  top: AppSpacing.s12,
                  bottom: AppSpacing.s18,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _phoneCount(),
                      const SizedBox(height: AppSpacing.s8),
                      Expanded(
                        child: _seats(
                          columns: 4,
                          small: true,
                          minRow: AppRoomSizes.seatMinPhone,
                          last: _settings(compact: true),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.s12),
                      ..._error(),
                      _mainButton(AppRoomSizes.startPhone, 33),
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

  /// A phone on its side: code and button left, seats right.
  Widget _landscape() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _phoneBar(),
      if (reconnecting) _connectionBar(AppSizes.minTouchTarget),
      Expanded(
        child: FillOrScroll(
          child: PageFrame(
            top: AppSpacing.s4,
            bottom: AppSpacing.s12,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: AppRoomSizes.sideNarrow,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _card(_phoneCode()),
                      const SizedBox(height: AppSpacing.s10),
                      Expanded(child: _settings(compact: true)),
                      const SizedBox(height: AppSpacing.s10),
                      ..._error(),
                      _mainButton(AppRoomSizes.enterPhone, 28),
                    ],
                  ),
                ),
                const SizedBox(width: AppRoomSizes.gap),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _phoneCount(),
                      const SizedBox(height: AppSpacing.s6),
                      Expanded(
                        child: _seats(
                          columns: 5,
                          small: true,
                          minRow: AppRoomSizes.seatMinLandscape,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );

  // ---- top ------------------------------------------------------------------

  Widget _topRow(bool narrow) => Row(
    children: [
      InteractiveSurface(
        semanticLabel: BrandLogo.brandName,
        onTap: openHome,
        radius: AppRadius.button,
        builder: (context, hovered) => Container(
          height: AppRoomSizes.logoBox,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s20),
          decoration: BoxDecoration(
            color: hovered ? AppColors.surfaceRaised : AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.button),
          ),
          child: const BrandLogo(size: 31),
        ),
      ),
      const SizedBox(width: AppSpacing.s18),
      Semantics(
        header: true,
        child: Text(
          l.roomLobby,
          style: AppPageText.display(38, color: AppColors.onDock),
        ),
      ),
      const SizedBox(width: AppSpacing.s18),
      Expanded(
        child: Semantics(
          liveRegion: true,
          child: Text(
            room == null
                ? l.roomConnecting
                : readyCount == 0
                ? l.roomLobbyCountNoneReady(max, '${players.length}')
                : l.roomLobbyCount(max, '${players.length}', '$readyCount'),
            maxLines: narrow ? 2 : 1,
            overflow: TextOverflow.ellipsis,
            style: AppPageText.body(
              narrow ? 16 : 18,
              weight: FontWeight.w600,
              color: AppColors.roundDone,
            ),
          ),
        ),
      ),
      const SizedBox(width: AppSpacing.s12),
      _leave(l.roomLeave, AppRoomSizes.leave),
    ],
  );

  Widget _leave(String label, double height) => AppButton(
    key: const ValueKey('room-leave'),
    label: label,
    semanticLabel: l.roomLeave,
    variant: AppButtonVariant.outlineDark,
    size: AppButtonSize.nav,
    height: height,
    onPressed: leave,
  );

  Widget _phoneBar() => PageFrame(
    child: SizedBox(
      height: AppPageSizes.headerHeightPhone,
      child: Row(
        children: [
          BrandLogo(
            size: AppPageSizes.logoPhone,
            color: AppColors.onDock,
            onTap: openHome,
          ),
          const SizedBox(width: AppSpacing.s12),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                room == null ? l.roomConnecting : l.roomLobby,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppPageText.display(
                  AppPageSizes.headerTitlePhone,
                  color: AppColors.roundDone,
                ),
              ),
            ),
          ),
          _leave(l.roomLeaveShort, AppSizes.buttonHeight40),
        ],
      ),
    ),
  );

  Widget _connectionBar(double height) => Semantics(
    liveRegion: true,
    child: Container(
      key: const ValueKey('room-reconnecting'),
      height: height,
      alignment: Alignment.center,
      color: AppColors.accent,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          l.roomReconnecting,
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

  // ---- seats ----------------------------------------------------------------

  Widget _phoneCount() => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Expanded(
        child: Text(
          room == null ? '' : l.roomLobbyHere(players.length),
          style: AppPageText.display(24, color: AppColors.onDock),
        ),
      ),
      if (readyCount > 0)
        Text(
          l.roomLobbyReady('$readyCount'),
          style: AppPageText.body(
            15,
            weight: FontWeight.w600,
            color: AppColors.roundDone,
          ),
        ),
    ],
  );

  Widget _seats({
    required int columns,
    required bool small,
    required double minRow,
    Widget? last,
  }) => RoomSeatGrid(
    columns: columns,
    minRowHeight: minRow,
    gap: small ? AppRoomSizes.seatGapPhone : AppRoomSizes.seatGap,
    last: last,
    children: [for (var seat = 1; seat <= max; seat++) _seat(seat, small)],
  );

  Widget _seat(int seat, bool small) {
    final player = players.where((p) => p.seat == seat).firstOrNull;
    if (room == null) {
      return Container(
        decoration: BoxDecoration(
          color: AppColors.dock,
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
      );
    }
    if (player == null) {
      return RoomEmptySeat(
        key: ValueKey('seat-$seat'),
        label: small ? l.roomInviteSeatShort : l.roomInviteSeat,
        semanticLabel: l.roomInviteSeatSemantic,
        phone: small,
        // The link works without a connection, too.
        onTap: actions?.copyLink,
      );
    }
    final status = l.roomStatus(player);
    final ready = player.ready || player.isOwner;
    final a = actions;
    final kick = a != null && room!.isOwner && !player.isMe;
    final edit = a != null && player.isMe && player.isGuest;
    return RoomPlayerCard(
      key: ValueKey('seat-$seat'),
      seat: seat,
      name: player.name,
      status: !player.isMe
          ? status
          : small
          ? l.roomYou
          : '${l.roomYou}, ${status.toLowerCase()}',
      avatarId: player.avatarId,
      ready: ready && player.connected,
      owner: player.isOwner,
      connected: player.connected,
      phone: small,
      semanticLabel: [
        player.name,
        if (player.isMe) l.roomYou,
        status,
        if (ready && status != l.roomStatusReady) l.roomStatusReady,
        if (kick) l.roomKickSemantic(player.name),
        if (edit) l.roomEditMe,
      ].join(', '),
      action: kick
          ? RoomCardAction.remove
          : edit
          ? RoomCardAction.edit
          : null,
      onTap: kick
          ? () => a.kick(player)
          : edit
          ? a.editMe
          : null,
    );
  }

  // ---- code -----------------------------------------------------------------

  Widget _card(Widget child) => FocusRingGround(
    color: AppColors.accentText,
    child: Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s18,
        AppSpacing.s16,
        AppSpacing.s18,
        AppSpacing.s18,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: child,
    ),
  );

  Widget _codeHead(double size) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Text(l.roomCodeLabel, style: AppPageText.display(size, height: 1)),
      const SizedBox(width: AppSpacing.s10),
      Expanded(
        child: Text(
          roomAddress(base),
          textAlign: TextAlign.end,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppPageText.body(
            size > 24 ? 15 : 14,
            weight: FontWeight.w600,
            height: 1.2,
            color: AppColors.textSecondary,
          ),
        ),
      ),
    ],
  );

  Widget _codeCard(bool narrow) => _card(
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _codeHead(27),
        const SizedBox(height: AppSpacing.s12),
        RoomCodeBoard(
          code: code,
          label: l.roomCodeLabel,
          leafHeight: low
              ? AppRoomSizes.leafLow
              : tall
              ? AppRoomSizes.leafTall
              : AppRoomSizes.leaf,
        ),
        const SizedBox(height: AppSpacing.s14),
        SizedBox(
          height: AppRoomSizes.qr,
          child: Row(
            children: [
              _qr(AppRoomSizes.qr),
              const SizedBox(width: AppSpacing.s14),
              Expanded(
                child: Column(
                  children: [
                    Expanded(child: _copy()),
                    const SizedBox(height: AppSpacing.s8),
                    Expanded(child: _whatsApp(short: narrow)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _phoneCode() => FocusRingGround(
    color: AppColors.accentText,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _codeHead(24),
        const SizedBox(height: AppSpacing.s8),
        RoomCodeBoard(
          code: code,
          label: l.roomCodeLabel,
          leafHeight: AppRoomSizes.leafPhone,
        ),
        const SizedBox(height: AppSpacing.s10),
        SizedBox(
          height: AppRoomSizes.sharePhone,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                // Its words need more of a narrow column.
                flex: window.height < AppRoomSizes.landscapeBelow ? 5 : 4,
                child: _copy(),
              ),
              const SizedBox(width: AppSpacing.s8),
              Expanded(flex: 4, child: _whatsApp(short: true)),
              const SizedBox(width: AppSpacing.s8),
              InteractiveSurface(
                key: const ValueKey('room-qr'),
                semanticLabel: l.roomShowQr,
                onTap: _shown?.showQr,
                radius: AppRadius.button,
                builder: (context, hovered) => Container(
                  width: AppRoomSizes.qrButton,
                  height: AppRoomSizes.sharePhone,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: hovered
                        ? AppColors.surfaceRaised
                        : AppColors.surface,
                    borderRadius: BorderRadius.circular(AppRadius.button),
                    border: Border.all(
                      width: AppPageSizes.outlineWidth,
                      color: AppColors.fieldBorder,
                    ),
                  ),
                  child: ExcludeSemantics(
                    child: QrCodeBox(
                      data: roomLink(base, code).toString(),
                      semanticLabel: '',
                      maxSize: AppRoomSizes.sharePhone - AppSpacing.s6,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  LobbyActions? get _shown => room == null ? null : actions;

  Widget _qr(double size) => InteractiveSurface(
    key: const ValueKey('room-qr'),
    semanticLabel: l.roomShowQr,
    onTap: _shown?.showQr,
    dimWhenDisabled: false,
    radius: AppRadius.small,
    builder: (context, hovered) => ExcludeSemantics(
      child: QrCodeBox(
        data: roomLink(base, code).toString(),
        semanticLabel: '',
        maxSize: size,
      ),
    ),
  );

  Widget _copy() => _share(
    'room-copy',
    l.roomCopyLink,
    AppButtonVariant.navy,
    _shown?.copyLink,
  );

  Widget _whatsApp({required bool short}) => _share(
    'room-whatsapp',
    short ? l.roomWhatsAppShort : l.roomWhatsApp,
    AppButtonVariant.outlined,
    _shown?.whatsApp,
  );

  Widget _share(
    String key,
    String label,
    AppButtonVariant variant,
    VoidCallback? onPressed,
  ) => AppButton(
    key: ValueKey(key),
    label: label,
    variant: variant,
    size: AppButtonSize.page,
    height: AppRoomSizes.sharePhone,
    fontSize: AppPageSizes.buttonNavyText,
    dense: true,
    fullWidth: true,
    fill: true,
    onPressed: onPressed,
  );

  // ---- settings and the button ------------------------------------------------

  Widget _settings({bool compact = false}) {
    final settings = room?.settings;
    if (settings == null) {
      return Container(
        decoration: BoxDecoration(
          color: AppColors.dock,
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
      );
    }
    final time = l.roomTime(settings.roundTimeLimitSeconds);
    final region = l.regionName(settings.filters.regionId);
    final eras = l.eraSummary(settings.filters.eraIds ?? const []);
    final kind = l.roomKind(settings.filters.kind);
    return RoomSettingsCard(
      title: compact ? l.roomSettingsShort : l.roomSettingsTitle,
      rows: [
        (l.playTimeTitle, time),
        (l.playRegionTitle, region),
        (l.playEraTitle, eras),
        (l.playKindTitle, kind),
      ],
      compactLines: compact
          ? [
              '$time, $region',
              // "AI" keeps its capitals inside the line.
              '$eras, ${settings.filters.kind == 'ai' ? kind : kind.toLowerCase()}',
            ]
          : null,
      changeLabel: l.roomChange,
      onChange: room!.isOwner ? actions?.changeSettings : null,
    );
  }

  List<Widget> _error() {
    final error = room?.actionError;
    if (error == null) return const [];
    return [
      Semantics(
        liveRegion: true,
        child: Text(
          l.messageFor(error),
          key: const ValueKey('room-error'),
          style: AppPageText.body(
            16,
            weight: FontWeight.w600,
            color: AppColors.accent,
          ),
        ),
      ),
      SizedBox(height: low ? AppSpacing.s6 : AppSpacing.s10),
    ];
  }

  Widget _mainButton(double height, double fontSize, {bool note = false}) {
    final a = _shown;
    final r = room;
    final owner = r == null || r.isOwner;
    if (owner) {
      final enough = players.where((p) => p.connected).length >= 2;
      return RoomActionButton(
        key: const ValueKey('room-start'),
        label: l.roomStart,
        note: r == null || !enough
            ? l.roomStartNeedsTwo
            : note
            ? l.roomStartNote
            : null,
        height: height,
        fontSize: fontSize,
        onPressed: enough ? a?.start : null,
      );
    }
    final ready = players.any((p) => p.isMe && p.ready);
    return RoomActionButton(
      key: const ValueKey('room-ready'),
      label: ready ? l.roomNotReady : l.roomReady,
      height: height,
      fontSize: fontSize,
      outlined: ready,
      onPressed: a == null ? null : () => a.setReady(!ready),
    );
  }
}
