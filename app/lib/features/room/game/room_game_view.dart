import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/map/caption_layout.dart';
import '../../../core/map/coordinate_format.dart';
import '../../../core/map/geo_point.dart';
import '../../../core/map/guess_map.dart';
import '../../../core/map/map_overlay.dart';
import '../../../core/map/map_regions.dart';
import '../../../core/map/nearest_place.dart';
import '../../../core/map/opening_camera.dart';
import '../../../core/map/player_pins.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_page_theme.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_room_theme.dart';
import '../../../core/theme/app_sizes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/fade_slide_in.dart';
import '../../../core/widgets/where_map_box.dart';
import '../../../l10n/app_localizations.dart';
import '../../../l10n/where_card_labels_l10n.dart';
import '../../guess/guess_providers.dart';
import '../room_state.dart';
import 'room_countdown.dart';
import 'room_finish.dart';
import 'room_game_actions.dart';
import 'room_game_metrics.dart';
import 'room_round_data.dart';
import 'room_round_desktop.dart';
import 'room_round_parts.dart';
import 'room_round_phone.dart';

/// A room while a game runs and after it (A13.6). It draws what the room's
/// controller says and keeps no time and no result of its own.
class RoomGameView extends StatelessWidget {
  const RoomGameView({super.key, required this.room, required this.actions});

  final RoomActive room;
  final RoomGameActions actions;

  @override
  Widget build(BuildContext context) => switch (room.phase) {
    final CountdownPhase p => RoomCountdown(
      room: room,
      phase: p,
      onLeave: actions.leave,
    ),
    final FinishedPhase p => RoomFinish(room: room, phase: p, actions: actions),
    PlayingPhase() || ResultPhase() => _RoundPage(room: room, actions: actions),
    LobbyPhase() => const SizedBox.shrink(),
  };
}

/// Rounds and their results. ONE map lives here from the first round to the
/// last result: always the same child of the same Stack, only its rectangle
/// changes. Moving a platform view in the tree would build it anew.
class _RoundPage extends ConsumerStatefulWidget {
  const _RoundPage({required this.room, required this.actions});

  final RoomActive room;
  final RoomGameActions actions;

  @override
  ConsumerState<_RoundPage> createState() => _RoundPageState();
}

class _RoundPageState extends ConsumerState<_RoundPage> {
  final GuessMapController _map = GuessMapController();
  final FocusNode _openFocus = FocusNode();

  /// Phone: 0 = "When?", 1 = "Where?".
  int _tab = 0;
  bool _open = false;

  // The name of the place near my pin.
  String? _place;
  GeoPoint? _placeOf;
  int _placeToken = 0;

  /// The map's way back to its opening view; the cover over it waits for it.
  Future<void>? _reset;

  @override
  void initState() {
    super.initState();
    _map.ready.addListener(_onReady);
    WidgetsBinding.instance.addPostFrameCallback((_) => _lookUp());
  }

  @override
  void dispose() {
    _map.ready.removeListener(_onReady);
    _openFocus.dispose();
    super.dispose();
  }

  static (int, int) _roundOf(RoomActive room) => switch (room.phase) {
    PlayingPhase(:final gameNo, :final roundNumber) ||
    ResultPhase(:final gameNo, :final roundNumber) => (gameNo, roundNumber),
    _ => (0, 0),
  };

  @override
  void didUpdateWidget(_RoundPage old) {
    super.didUpdateWidget(old);
    if (_roundOf(old.room) != _roundOf(widget.room)) {
      _tab = 0;
      _open = false;
      _placeToken++;
      _place = null;
      _placeOf = null;
      _map.savedCamera = null;
      _reset = _resetMap();
    } else if (_open && !_canOpen) {
      _open = false;
    }
    if (_pin != _placeOf) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _lookUp());
    }
  }

  /// Enlarging is for guessing and for looking while the others guess.
  bool get _canOpen => widget.room.phase is PlayingPhase;

  Future<void> _resetMap() async {
    // The new round's empty map has to reach the platform view first.
    for (var i = 0; i < 2; i++) {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    _map.resetCamera();
    await _map.settled();
  }

  // ---- the place near my pin ------------------------------------------------------

  /// Mine only, and only while the round is open.
  GeoPoint? get _pin {
    if (widget.room.phase is! PlayingPhase) return null;
    final draft = widget.room.draft;
    return switch (draft?.guess) {
      Sending(:final guess) || Sent(:final guess) => guess.point,
      NotSent() => draft?.pin,
      TimeUp() || null => null,
    };
  }

  void _onReady() {
    // Told in the middle of a build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_map.ready.value) return;
      _placeOf = null;
      unawaited(_lookUp());
    });
  }

  Future<void> _lookUp() async {
    if (!mounted) return;
    final pin = _pin;
    if (pin == _placeOf) return;
    _placeOf = pin;
    final token = ++_placeToken;
    if (_place != null) setState(() => _place = null);
    if (pin == null) return;
    final wl = AppLocalizations.of(context).whereLabels;
    final lang = Localizations.localeOf(context).languageCode;
    final found = await _map.placesNear(pin);
    if (!mounted || token != _placeToken) return;
    final near = pickNearestPlace(pin, found, languageCode: lang);
    if (near == null) return;
    setState(
      () => _place = near.near
          ? wl.nearPlace(near.name)
          : wl.nearestPlace(near.name),
    );
  }

  // ---- map ------------------------------------------------------------------------

  void _setOpen(bool open) {
    if (_open == open) return;
    setState(() => _open = open);
    if (!open) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _openFocus.context != null) _openFocus.requestFocus();
      });
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (!_open ||
        event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.escape) {
      return KeyEventResult.ignored;
    }
    _setOpen(false);
    return KeyEventResult.handled;
  }

  String _placeText(AppLocalizations l, RoomRoundData d, bool phone) {
    if (d is! RoomPlayData) return '';
    final pin = d.pin;
    if (pin == null) {
      if (d.timeUp) return l.guessNoGuessShort;
      return phone ? l.guessMapHintTap : l.guessMapHintClick;
    }
    return _place ?? formatCoordinate(pin, l.whereLabels.coordinates);
  }

  GuessMapConfig _config(
    RoomRoundData d,
    RoomStage stage,
    String place,
    String lang,
  ) {
    final phone = stage is RoomPhoneStage;
    final region = widget.room.settings.filters.regionId;
    switch (d) {
      case final RoomPlayData p:
        return GuessMapConfig(
          overlay: buildMapOverlay(selected: p.pin),
          tapEnabled: p.draft.guess is NotSent,
          languageCode: lang,
          onTap: widget.actions.setPin,
          initialBounds: boundsForRegion(region),
          worldCamera: phone ? phoneOpeningCamera : null,
          attributionTop: phone,
          attributionRightInset: phone && _open
              ? AppSizes.mapAttributionTopInset
              : 0,
        );
      case final RoomResultData r:
        return GuessMapConfig(
          overlay: r.overlay(phone: phone),
          tapEnabled: false,
          languageCode: lang,
          onTap: (_) {},
          initialBounds: boundsForRegion(region),
          worldCamera: phone ? phoneOpeningCamera : null,
          playerStyle: phone ? PlayerPinStyle.phone : PlayerPinStyle.desktop,
          fitPadding: EdgeInsets.all(phone ? AppSpacing.s24 : AppSpacing.s48),
          captionReserve: _reserved(r, stage),
          attributionTop: phone,
          attributionRightInset: phone ? AppSizes.mapAttributionTopInset : 0,
          attributionEnd: !phone,
        );
    }
  }

  /// The boxes over the result map; pins and labels keep off them.
  MapReservedAreas _reserved(RoomResultData d, RoomStage stage) {
    const air = AppSpacing.s4;
    switch (stage) {
      case RoomDesktopStage():
        const inset = AppSizes.photoOverlayInset;
        final closest = RoomClosestBox.sizeOf(
          d,
          maxWidth: RoomDesktopResultOver.closestRoom(stage),
        );
        return MapReservedAreas(
          topLeft: Size(
            inset + RoomLogoBox.width() + air,
            inset + AppRoomSizes.logoBox + air,
          ),
          topRight: closest == null
              ? Size.zero
              : Size(inset + closest.width + air, inset + closest.height + air),
          bottomLeft: Size(
            inset + stage.answerWidth + air,
            AppRoomSizes.mapFoot +
                RoomDesktopResultOver.answerHeight(stage) +
                air,
          ),
          bottomRight: const Size(
            inset + AppSizes.buttonHeight48 + air,
            AppRoomSizes.mapFoot +
                2 * AppSizes.buttonHeight48 +
                AppSpacing.s8 +
                air,
          ),
          bottom: AppSizes.mapAttributionLine + air,
        );
      case RoomPhoneStage():
        final closest = RoomClosestBox.sizeOf(
          d,
          maxWidth: _closestRoom(stage),
          phone: true,
        );
        return MapReservedAreas(
          topLeft: Size(
            stage.map.width - AppSizes.mapAttributionTopInset,
            AppSizes.mapAttributionReserve,
          ),
          topRight: const Size.square(
            AppSpacing.s12 + AppSizes.minTouchTarget + air,
          ),
          bottomLeft: closest == null
              ? Size.zero
              : Size(
                  AppSpacing.s12 + closest.width + air,
                  AppSpacing.s12 + closest.height + air,
                ),
        );
    }
  }

  double _closestRoom(RoomPhoneStage stage) =>
      stage.map.width - 2 * AppSpacing.s12;

  Widget _mapBox(
    AppLocalizations l,
    RoomRoundData d,
    RoomStage stage,
    String place,
    String lang,
  ) {
    final wl = l.whereLabels;
    final phone = stage is RoomPhoneStage;
    final result = d is RoomResultData;
    return WhereMapBox(
      key: const ValueKey('room-map-box'),
      config: _config(d, stage, place, lang),
      mapBuilder: ref.watch(guessMapBuilderProvider),
      controller: _map,
      semanticLabel: result ? l.roomResultMapSemantic : wl.mapSemanticLabel,
      semanticValue: result
          ? [?d.answer?.place, ?d.closestText].join(', ')
          : place,
      semanticHint: result ? '' : wl.mapSemanticHint,
      zoomInLabel: wl.zoomIn,
      zoomOutLabel: wl.zoomOut,
      interactive: d is RoomPlayData && d.draft.guess is NotSent,
      onDropAtCenter: widget.actions.setPin,
      loadLabels: wl.mapLoad,
      showZoomButtons: !result && (!phone || _open),
      zoomButtonSize: phone
          ? AppIconButtonSize.medium44
          : AppIconButtonSize.small36,
      focusRingInside: true,
      borderRadius: result || phone && _open ? 0 : AppRadius.card,
      expandButton: result || phone
          ? null
          : AppIconButton(
              key: const ValueKey('map-enlarge'),
              icon: _open ? LucideIcons.minimize2 : LucideIcons.maximize2,
              semanticLabel: _open ? l.guessMapShrink : l.whereExpand,
              size: AppIconButtonSize.small36,
              onPressed: () => _setOpen(!_open),
            ),
    );
  }

  // ---- page -----------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final room = widget.room;
    final RoomRoundData d = switch (room.phase) {
      final PlayingPhase p => RoomPlayData(l, lang, room, p),
      final ResultPhase p => RoomResultData(l, lang, room, p),
      _ => throw StateError('no round'),
    };
    return Focus(
      onKeyEvent: _onKey,
      autofocus: true,
      skipTraversal: true,
      child: Scaffold(
        backgroundColor: AppColors.film,
        body: LayoutBuilder(
          builder: (context, box) {
            final stage = RoomStage.of(
              window: box.biggest,
              insets: MediaQuery.paddingOf(context),
              view: d.view,
              waiting: d is RoomPlayData ? d.waiting.length : 0,
              rows: d is RoomResultData ? d.ranking.length : 0,
              skip: room.isOwner,
            );
            return _page(l, lang, d, stage);
          },
        ),
      ),
    );
  }

  Widget _page(
    AppLocalizations l,
    String lang,
    RoomRoundData d,
    RoomStage stage,
  ) {
    final phone = stage is RoomPhoneStage;
    final place = _placeText(l, d, phone);
    final hidden =
        phone &&
        d is RoomPlayData &&
        (d.view == RoomStageView.sent || _tab == 0);
    final open = _open && !hidden;
    final rect = open ? stage.mapOpen : stage.map;
    final edge = open && !phone ? AppSizes.photoFrameBorder : 0.0;
    final round = _roundOf(widget.room);
    return Stack(
      fit: StackFit.expand,
      children: [
        KeyedSubtree(
          key: const ValueKey('room-page'),
          child: switch (stage) {
            RoomDesktopStage() => RoomDesktopPage(
              stage: stage,
              data: d,
              actions: widget.actions,
              place: place,
              mapOpen: open,
            ),
            RoomPhoneStage() => RoomPhonePage(
              stage: stage,
              data: d,
              actions: widget.actions,
              place: place,
              tab: _tab,
              onTab: (i) => setState(() {
                _tab = i;
                _open = false;
              }),
            ),
          },
        ),
        if (open && !phone)
          Positioned.fromRect(
            key: const ValueKey('room-map-away'),
            rect: stage.map,
            child: Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.surfaceRaised,
                borderRadius: BorderRadius.circular(AppRadius.card),
              ),
              child: Text(
                l.whereExpandedPlaceholder,
                style: AppPageText.body(15, color: AppColors.textSecondary),
              ),
            ),
          ),
        Positioned.fromRect(
          key: const ValueKey('room-map'),
          rect: rect,
          child: Offstage(
            offstage: hidden,
            child: Container(
              padding: EdgeInsets.all(edge),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(
                  result(d) ? 0 : AppRadius.card,
                ),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _mapBox(l, d, stage, place, lang),
                  // The last round's drawing until the map has let go of it.
                  if (_reset case final reset? when d is RoomPlayData)
                    FadingCover(
                      key: ValueKey('map-cover-$round'),
                      color: AppColors.surfaceRaised,
                      borderRadius: BorderRadius.circular(AppRadius.card),
                      waitFor: () => reset,
                    ),
                ],
              ),
            ),
          ),
        ),
        if (d is RoomPlayData && phone && !hidden)
          _phoneFooter(l, d, stage, rect, place),
        if (d is RoomResultData)
          Positioned.fromRect(
            key: const ValueKey('room-over'),
            rect: rect,
            child: switch (stage) {
              RoomDesktopStage() => RoomDesktopResultOver(
                stage: stage,
                data: d,
                actions: widget.actions,
                map: _map,
              ),
              RoomPhoneStage() => RoomPhoneResultOver(
                data: d,
                maxWidth: _closestRoom(stage),
                onLeave: widget.actions.leave,
              ),
            },
          ),
        if (d.lost) ?_lost(d, stage),
        if (d.error case final text?) _error(text, d, stage),
      ],
    );
  }

  static bool result(RoomRoundData d) => d is RoomResultData;

  Widget _phoneFooter(
    AppLocalizations l,
    RoomPlayData d,
    RoomPhoneStage stage,
    Rect map,
    String place,
  ) => Positioned(
    key: const ValueKey('room-map-footer'),
    left: map.left + AppSpacing.s8,
    right: stage.window.width - map.right + AppSpacing.s8,
    bottom:
        stage.window.height -
        map.bottom +
        AppSpacing.s8 +
        (_open ? stage.insets.bottom : 0),
    child: RoomPhoneMapFooter(
      l: l,
      place: place,
      open: _open,
      hasPin: d.pin != null,
      openFocus: _openFocus,
      onOpen: () => _setOpen(true),
      onClose: () => _setOpen(false),
    ),
  );

  /// The lost connection's bar where the page itself has no place for it.
  Widget? _lost(RoomRoundData d, RoomStage stage) => switch (stage) {
    RoomDesktopStage(:final film) => Positioned(
      left: 0,
      top: 0,
      width: film.filmWidth,
      child: RoomConnectionBar(height: film.photoFrame.top),
    ),
    RoomPhoneStage() when d is RoomResultData || _open => Positioned(
      left: stage.map.left,
      top: stage.top,
      width: d is RoomResultData ? stage.map.width : stage.mapOpen.width,
      child: const RoomConnectionBar(height: AppPageSizes.holesHeight),
    ),
    RoomPhoneStage() => null,
  };

  /// Over the button it is about.
  Widget _error(String text, RoomRoundData d, RoomStage stage) {
    final (Rect across, double above) = switch (stage) {
      RoomDesktopStage(:final side, :final gap, :final tier) => (
        side.deflate(AppSpacing.s8),
        side.bottom -
            (switch (d) {
              RoomPlayData() when d.view == RoomStageView.sent => 0,
              RoomPlayData() => tier.actionHeight + gap,
              RoomResultData() => stage.skip ? stage.skipHeight + gap : 0,
            }) -
            AppSpacing.s8,
      ),
      RoomPhoneStage(:final column) => (
        column.deflate(AppSpacing.s8),
        d is RoomResultData
            ? stage.window.height - stage.skipArea - AppSpacing.s8
            : stage.landscape
            ? stage.window.height - stage.actions - AppSpacing.s8
            : stage.panelTop - AppSpacing.s8,
      ),
    };
    return Positioned(
      key: const ValueKey('room-error'),
      left: across.left,
      width: across.width,
      bottom: stage.window.height - above,
      child: IgnorePointer(child: RoomErrorBox(text: text)),
    );
  }
}
