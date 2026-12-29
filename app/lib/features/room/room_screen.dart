import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_router.dart';
import '../../core/api/game_error.dart';
import '../../core/format/score_format.dart';
import '../../core/room/room_code.dart';
import '../../core/theme/app_page_theme.dart';
import '../../core/theme/app_room_theme.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_confirm_dialog.dart';
import '../../core/widgets/qr_code_box.dart';
import '../../core/widgets/room_code_input.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/game_error_l10n.dart';
import '../game_over/game_over_providers.dart';
import 'game/room_game_actions.dart';
import 'game/room_game_view.dart';
import 'game/room_ranking.dart';
import 'game/room_share.dart';
import 'game/room_stories_dialog.dart';
import 'room_controller.dart';
import 'room_identity_dialog.dart';
import 'room_identity_storage.dart';
import 'room_link.dart';
import 'room_lobby.dart';
import 'room_notice.dart';
import 'room_settings_dialog.dart';
import 'room_state.dart';

/// `/oda/<code>` (A13.5): enters the room and shows whatever state it is in.
class RoomScreen extends StatelessWidget {
  const RoomScreen({super.key, required this.code});

  final String code;

  @override
  Widget build(BuildContext context) => parseRoomCode(code) == code
      ? _Room(code: code)
      // Cannot be a code: nobody is asked, so no attempt is used up.
      : _NotFound(code: code);
}

/// "Not found" with the code boxes for another try.
class _NotFound extends StatelessWidget {
  const _NotFound({required this.code, this.onSameCode});

  final String code;
  final VoidCallback? onSameCode;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return RoomNotice(
      title: l.roomNotFoundTitle,
      body: l.roomNotFoundBody,
      extra: RoomCodeForm(
        hint: l.roomCodeHint,
        rejectedText: l.roomCodeRejected,
        fieldLabel: l.roomCodeField,
        actionLabel: l.roomEnter,
        onLight: true,
        onSubmit: (typed) => typed == code
            ? onSameCode?.call()
            : context.go(AppRoutes.room(typed)),
      ),
      actions: [
        (
          label: l.roomCreateTitle,
          onPressed: () => context.go(AppRoutes.rooms),
        ),
      ],
    );
  }
}

class _Room extends ConsumerStatefulWidget {
  const _Room({required this.code});

  final String code;

  @override
  ConsumerState<_Room> createState() => _RoomState();
}

class _RoomState extends ConsumerState<_Room> {
  static const Duration _noticeTime = Duration(seconds: 2);

  /// True while the open window still makes sense for a state; null = none.
  bool Function(RoomActive room)? _windowFits;

  // The guest's chosen look, sent once per room.
  bool _identityDone = false;
  bool _identityBusy = false;
  int _identityTries = 0;

  AppLocalizations get _l => AppLocalizations.of(context);
  RoomController get _ctrl =>
      ref.read(roomControllerProvider(widget.code).notifier);
  RoomState get _state => ref.read(roomControllerProvider(widget.code));

  void _go(String route) => context.go(route);
  void _toRooms() => _go(AppRoutes.rooms);

  void _say(String text) => ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), duration: _noticeTime));

  // ---- changes in the room ------------------------------------------------------

  void _onState(RoomState? before, RoomState now) {
    if (_windowFits case final fits? when !(now is RoomActive && fits(now))) {
      _closeWindows();
    }
    if (now is RoomEnded && now.reason == RoomEnd.left) return _toRooms();
    if (now is! RoomActive || now.phase is! LobbyPhase) return;
    if (before is RoomActive && before.roomId == now.roomId) {
      if (now.isOwner && !before.isOwner && before.ownerSeat != null) {
        _say(_l.roomNowOwner);
      } else if (!now.isOwner && before.settings != now.settings) {
        _say(_l.roomSettingsChanged);
      }
    }
    unawaited(_applyIdentity());
  }

  /// The guest's own name and avatar from this browser, once per room. A name
  /// that cannot be used here stays the automatic one, and that is said.
  Future<void> _applyIdentity() async {
    if (_identityDone || _identityBusy) return;
    _identityBusy = true;
    final storage = ref.read(roomIdentityStorageProvider);
    final saved = await storage.load();
    while (mounted && !_identityDone && _identityTries < 3) {
      final room = _state;
      if (room is! RoomActive || room.phase is! LobbyPhase) break;
      if (room.busy != null || room.link != RoomLink.online) break;
      final me = room.players.where((p) => p.isMe).firstOrNull;
      if (me == null) break;
      final name = saved.name == me.name ? null : saved.name;
      final avatar = saved.avatarId == me.avatarId ? null : saved.avatarId;
      if (!me.isGuest ||
          saved.appliedRoomId == room.roomId ||
          name == null && avatar == null) {
        _identityDone = true;
        break;
      }
      _identityTries++;
      final error = await _run(
        () => _ctrl.setIdentity(displayName: name, avatarId: avatar),
      );
      if (!mounted) return;
      switch (error) {
        case null:
          _identityDone = true;
        case NicknameTaken() || NicknameReserved() || NicknameInvalid():
          _identityDone = true;
          // The server refused both together.
          if (avatar != null) {
            await _run(() => _ctrl.setIdentity(avatarId: avatar));
          }
          if (!mounted) return;
          _say(_l.roomNameNotUsed(name!, me.name));
        case RoomNotInLobby() || RoomNotFound() || RoomIsClosed():
          _identityTries--;
          _identityBusy = false;
          return;
        default:
          break;
      }
      if (_identityDone) unawaited(storage.save(saved.appliedTo(room.roomId)));
    }
    _identityBusy = false;
  }

  /// Runs an action whose error belongs somewhere else than over the button.
  Future<GameError?> _run(Future<void> Function() action) async {
    await action();
    if (!mounted) return null;
    final state = _state;
    if (state is! RoomActive) return null;
    final error = state.actionError;
    if (error != null) _ctrl.clearError();
    return error;
  }

  // ---- windows over the page ------------------------------------------------------

  Future<T?> _open<T>(
    bool Function(RoomActive room) fits,
    Widget Function(BuildContext context) build,
  ) async {
    if (_windowFits != null) return null;
    _windowFits = fits;
    try {
      return await showDialog<T>(context: context, builder: build);
    } finally {
      _windowFits = null;
    }
  }

  /// Also what was opened from a window (the region choice).
  void _closeWindows() {
    final page = ModalRoute.of(context);
    Navigator.of(context, rootNavigator: true).popUntil((r) => r == page);
  }

  String? _text(GameError? error) =>
      error == null ? null : _l.messageFor(error);

  Future<void> _changeSettings(RoomActive room) => _open<bool>(
    (now) => now.phase is LobbyPhase && now.isOwner,
    (_) => RoomSettingsDialog(
      settings: room.settings,
      onSave: (next) async =>
          _text(await _run(() => _ctrl.updateSettings(next))),
    ),
  );

  Future<void> _kick(RoomPlayer player) async {
    final l = _l;
    bool here(RoomActive now) =>
        now.phase is LobbyPhase &&
        now.isOwner &&
        now.players.any((p) => p.joinNo == player.joinNo);
    final yes = await _open<bool>(
      here,
      (_) => AppConfirmDialog(
        title: l.roomKickTitle(player.name),
        body: l.roomKickBody,
        confirmLabel: l.roomKickConfirm,
        otherLabel: l.roomCancel,
        danger: true,
      ),
    );
    if (!mounted || yes != true) return;
    await _ctrl.kick(seat: player.seat, joinNo: player.joinNo);
  }

  Future<void> _editMe(RoomPlayer me) async {
    await _open<bool>(
      (now) => now.phase is LobbyPhase,
      (_) => RoomIdentityDialog(
        name: me.name,
        avatarId: me.avatarId,
        onSave: (name, avatarId) async {
          final newName = name == me.name ? null : name;
          final newAvatar = avatarId == me.avatarId ? null : avatarId;
          if (newName == null && newAvatar == null) return null;
          final storage = ref.read(roomIdentityStorageProvider);
          final error = await _run(
            () => _ctrl.setIdentity(displayName: newName, avatarId: newAvatar),
          );
          if (error != null) return mounted ? _text(error) : null;
          _identityDone = true;
          final saved = await storage.load();
          await storage.save(
            RoomIdentity(
              name: newName ?? saved.name,
              avatarId: newAvatar ?? saved.avatarId,
              appliedRoomId: mounted
                  ? (_state is RoomActive
                        ? (_state as RoomActive).roomId
                        : null)
                  : null,
            ),
          );
          return null;
        },
      ),
    );
  }

  Future<void> _showQr() {
    final l = _l;
    final link = roomLink(ref.read(roomLinkBaseProvider), widget.code);
    return _open<void>(
      (now) => now.phase is LobbyPhase,
      (context) => PageDialog(
        title: l.roomQr,
        maxWidth: AppRoomSizes.confirmDialog,
        children: [
          Center(
            child: QrCodeBox(
              data: link.toString(),
              semanticLabel: '${l.roomQr}, ${widget.code.split('').join(' ')}',
              minSize: AppRoomSizes.qrDialog,
            ),
          ),
          const SizedBox(height: AppSpacing.s8),
          ExcludeSemantics(
            child: Text(
              widget.code,
              textAlign: TextAlign.center,
              style: AppPageText.display(40),
            ),
          ),
          const SizedBox(height: AppSpacing.s14),
          AppButton(
            key: const ValueKey('qr-close'),
            label: l.roomClose,
            variant: AppButtonVariant.outlined,
            size: AppButtonSize.page,
            height: AppPageSizes.buttonNavyHeight,
            fontSize: AppPageSizes.buttonNavyText,
            fullWidth: true,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  // ---- invitation ---------------------------------------------------------------------

  Uri get _link => roomLink(ref.read(roomLinkBaseProvider), widget.code);

  Future<void> _copyLink() async {
    var copied = true;
    try {
      await ref.read(shareActionsProvider).copyText(_link.toString());
    } on Object {
      copied = false;
    }
    if (mounted) _say(copied ? _l.roomLinkCopied : _l.roomLinkCopyFailed);
  }

  Future<void> _whatsApp() async {
    final text = _l.roomInvite(widget.code, _link.toString());
    try {
      await ref.read(shareActionsProvider).openUrl(whatsAppLink(text));
    } on Object {
      // A blocked window: the link can still be copied.
    }
  }

  // ---- what is shown --------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    ref.listen(roomControllerProvider(widget.code), _onState);
    return switch (ref.watch(roomControllerProvider(widget.code))) {
      RoomConnecting(:final reconnecting) => RoomLobby(
        code: widget.code,
        actions: null,
        reconnecting: reconnecting,
      ),
      RoomWaiting(:final reconnecting) => RoomNotice(
        title: _l.roomRunningTitle,
        body: _l.roomRunningBody,
        extraNote: reconnecting ? _l.roomReconnecting : null,
        actions: [(label: _l.roomCancel, onPressed: _toRooms)],
      ),
      final RoomRefused s => _refused(s),
      final RoomEnded s => _ended(s.reason),
      RoomFailed(:final error) => RoomNotice(
        title: _l.roomFailedTitle,
        body: _l.messageFor(error),
        actions: [
          (label: _l.roomRetry, onPressed: _ctrl.retry),
          (label: _l.roomOtherRoom, onPressed: _toRooms),
        ],
      ),
      final RoomActive s when s.phase is LobbyPhase => _lobby(s),
      final RoomActive s => RoomGameView(room: s, actions: _gameActions(s)),
    };
  }

  Widget _lobby(RoomActive room) => RoomLobby(
    code: room.code,
    room: room,
    reconnecting: room.link == RoomLink.reconnecting,
    actions: LobbyActions(
      leave: () => _ctrl.leave(),
      copyLink: _copyLink,
      whatsApp: _whatsApp,
      showQr: _showQr,
      changeSettings: () => _changeSettings(room),
      start: () => _ctrl.start(),
      setReady: (ready) => _ctrl.setReady(ready),
      kick: _kick,
      editMe: () {
        final me = room.players.where((p) => p.isMe).firstOrNull;
        if (me != null) unawaited(_editMe(me));
      },
    ),
  );

  // ---- game ------------------------------------------------------------------------------

  RoomGameActions _gameActions(RoomActive room) => RoomGameActions(
    leave: () => unawaited(_leaveGame(room)),
    setYear: _ctrl.setYear,
    setPin: _ctrl.setPin,
    submit: _ctrl.submitGuess,
    skipResult: () => unawaited(_ctrl.skipResult()),
    playAgain: () => unawaited(_ctrl.playAgain()),
    copyResult: () => unawaited(_copyResult()),
    whatsAppResult: () => unawaited(_whatsAppResult()),
    openShare: () => unawaited(_openShare(room)),
    openStories: () => unawaited(_openStories(room)),
  );

  /// Asks while the game runs: there is no way back into it.
  Future<void> _leaveGame(RoomActive room) async {
    if (room.phase is! FinishedPhase) {
      final l = _l;
      final yes = await _open<bool>(
        (now) => now.phase is! LobbyPhase,
        (_) => AppConfirmDialog(
          title: l.roomLeaveGameTitle,
          body: l.roomLeaveGameBody,
          confirmLabel: l.roomLeaveShort,
          otherLabel: l.roomCancel,
          danger: true,
        ),
      );
      if (!mounted || yes != true) return;
    }
    await _ctrl.leave();
  }

  Future<void> _openStories(RoomActive room) async {
    final phase = room.phase;
    if (phase is! FinishedPhase) return;
    await _open<void>(
      (now) => now.phase is FinishedPhase,
      (_) => RoomStoriesDialog(rounds: phase.rounds),
    );
  }

  Future<void> _openShare(RoomActive room) => _open<void>(
    (now) => now.phase is FinishedPhase,
    (_) => RoomShareDialog(actions: _gameActions(room)),
  );

  /// Names and totals; no answer and no code. Null when the game is gone.
  String? _resultText() {
    final room = _state;
    if (room is! RoomActive) return null;
    final phase = room.phase;
    if (phase is! FinishedPhase) return null;
    final lang = Localizations.localeOf(context).languageCode;
    return buildRoomShareText(
      heading: _l.roomShareHeading,
      ranking: [
        for (final r in finalRanking(room, phase))
          (rank: r.rank, name: r.face.name, total: formatScore(r.total, lang)),
      ],
      site: ref.read(siteNameProvider),
    );
  }

  Future<void> _copyResult() async {
    final text = _resultText();
    if (text == null) return;
    var copied = true;
    try {
      await ref.read(shareActionsProvider).copyText(text);
    } on Object {
      copied = false;
    }
    if (mounted) _say(copied ? _l.gameOverCopied : _l.gameOverCopyFailed);
  }

  Future<void> _whatsAppResult() async {
    final text = _resultText();
    if (text == null) return;
    try {
      await ref.read(shareActionsProvider).openUrl(whatsAppLink(text));
    } on Object {
      // A blocked window: the text can still be copied.
    }
  }

  Widget _refused(RoomRefused s) {
    final other = (label: _l.roomOtherRoom, onPressed: _toRooms);
    final retry = (label: _l.roomRetry, onPressed: _ctrl.retry);
    final create = (label: _l.roomCreateTitle, onPressed: _toRooms);
    switch (s.reason) {
      case RoomRefusal.notFound:
        return _NotFound(code: widget.code, onSameCode: _ctrl.retry);
      case RoomRefusal.full:
        return RoomNotice(
          title: s.wasWaiting ? _l.roomFilledTitle : _l.roomFullTitle,
          body: s.wasWaiting ? _l.roomFilledBody : _l.roomFullBody,
          actions: [retry, other],
        );
      case RoomRefusal.kicked:
        return _kicked();
      case RoomRefusal.tooManyAttempts:
        final left = s.retryIn;
        return RoomNotice(
          title: _l.roomAttemptsTitle,
          body: left == null
              ? _l.roomAttemptsOver
              : left >= 60
              ? _l.roomAttemptsMinutes((left / 60).ceil())
              : _l.roomAttemptsSeconds(left),
          actions: [
            (label: _l.roomRetry, onPressed: left == null ? _ctrl.retry : null),
            create,
          ],
        );
      case RoomRefusal.inOtherRoom:
        final code = s.otherCode ?? '';
        final inGame =
            s.otherPhase != RoomPhaseName.lobby &&
            s.otherPhase != RoomPhaseName.finished;
        return RoomNotice(
          title: _l.roomOtherTitle,
          body: inGame ? _l.roomOtherBodyGame(code) : _l.roomOtherBody(code),
          actions: [
            (label: _l.roomOtherSwitch, onPressed: _ctrl.joinLeavingOther),
            (
              label: _l.roomOtherBack,
              onPressed: () => _go(AppRoutes.room(code)),
            ),
          ],
        );
    }
  }

  Widget _kicked() => RoomNotice(
    title: _l.roomKickedTitle,
    body: _l.roomKickedBody,
    actions: [
      (label: _l.roomCreateTitle, onPressed: _toRooms),
      (label: _l.roomOtherRoom, onPressed: _toRooms),
    ],
  );

  Widget _ended(RoomEnd reason) {
    final other = (label: _l.roomOtherRoom, onPressed: _toRooms);
    switch (reason) {
      case RoomEnd.kicked:
        return _kicked();
      case RoomEnd.closed:
        return RoomNotice(
          title: _l.roomClosedTitle,
          body: _l.roomClosedBody,
          actions: [(label: _l.roomCreateNew, onPressed: _toRooms)],
        );
      case RoomEnd.left:
        // The page is on its way to /oda.
        return RoomLobby(code: widget.code, actions: null);
      case RoomEnd.leftElsewhere:
        return RoomNotice(
          title: _l.roomLeftTitle,
          body: _l.roomLeftBody,
          actions: [(label: _l.roomBackIn, onPressed: _ctrl.retry), other],
        );
      case RoomEnd.accountChanged:
        return RoomNotice(
          title: _l.roomAccountTitle,
          body: _l.roomAccountBody,
          actions: [
            (label: _l.roomAccountEnter, onPressed: _ctrl.retry),
            other,
          ],
        );
      case RoomEnd.signedOut:
        return RoomNotice(
          title: _l.roomSignedOutTitle,
          body: _l.roomSignedOutBody,
          actions: [(label: _l.roomEnterAgain, onPressed: _ctrl.retry)],
        );
    }
  }
}
