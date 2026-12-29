import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../../../core/theme/app_page_theme.dart';
import '../../../core/theme/app_room_theme.dart';
import '../../../core/theme/app_sizes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../guess/desktop/desktop_metrics.dart';
import '../../guess/mobile/phone_metrics.dart';

/// What the page with the map shows.
enum RoomStageView { guessing, sent, result }

/// Where everything of a round stands, from the window alone (A13.6).
///
/// The map is ONE platform view that is never moved in the widget tree: the
/// page draws around [map], and only this rectangle changes.
sealed class RoomStage {
  const RoomStage(this.window, this.view);

  factory RoomStage.of({
    required Size window,
    required EdgeInsets insets,
    required RoomStageView view,
    int waiting = 0,
    int rows = 0,
    bool skip = false,
  }) =>
      window.width < AppPageSizes.wideBreakpoint ||
          window.height < AppRoomSizes.landscapeBelow
      ? RoomPhoneStage(window, view, insets: insets, rows: rows, skip: skip)
      : RoomDesktopStage(
          window,
          view,
          waiting: waiting,
          rows: rows,
          skip: skip,
        );

  final Size window;
  final RoomStageView view;

  /// The map at its normal size.
  Rect get map;

  /// The map after "enlarge"; the result has no such button.
  Rect get mapOpen;
}

/// The film column on the left and the cards on the right.
class RoomDesktopStage extends RoomStage {
  RoomDesktopStage(
    super.window,
    super.view, {
    this.waiting = 0,
    this.rows = 0,
    this.skip = false,
  }) : film = DesktopGuessMetrics.of(window);

  final DesktopGuessMetrics film;

  /// People who have not guessed yet, after I have.
  final int waiting;

  /// People in the ranking.
  final int rows;

  /// The owner's "go on now" button is there.
  final bool skip;

  DesktopTier get tier => film.tier;
  double get gap => tier.gap;
  bool get low => window.height < AppRoomSizes.lowBelow;

  Rect get side => Rect.fromLTWH(
    window.width - DesktopGuessMetrics.margin - film.sideWidth,
    DesktopGuessMetrics.margin,
    film.sideWidth,
    film.sideHeight,
  );

  /// One line: the title with the place after it, or only the place.
  double get whereHeader =>
      tier.titles ? AppSizes.desktopCardTitleRow : AppSizes.desktopPlaceLine;

  double get _whereFixed => 2 * tier.lightPadding + whereHeader + gap;

  double get _title => AppSizes.desktopCardTitleRow;

  // ---- my guess is sent -------------------------------------------------------

  double get sentFlap => math.min(AppRoomSizes.sentFlap, film.flapHeight * 0.8);
  double get sentCard => 2 * tier.darkPadding + _title + gap + sentFlap;

  int get _waitRows => (waiting / 2).ceil();

  double _waitNatural(double tile) => waiting == 0
      ? 2 * tier.darkPadding + _title
      : 2 * tier.darkPadding +
            _title +
            gap +
            _waitRows * tile +
            (_waitRows - 1) * AppRoomSizes.waitGap;

  double get _waitRoom => math.max(
    2 * tier.darkPadding + _title + gap + AppRoomSizes.waitTileLow,
    side.height -
        tier.statusHeight -
        sentCard -
        3 * gap -
        _whereFixed -
        AppRoomSizes.waitMapMin,
  );

  double get waitTile => _waitNatural(AppRoomSizes.waitTile) <= _waitRoom
      ? AppRoomSizes.waitTile
      : AppRoomSizes.waitTileLow;

  /// Many people on a low window: the tiles scroll inside.
  double get waitCard => math.min(_waitNatural(waitTile), _waitRoom);

  // ---- "Nerede?" ----------------------------------------------------------------

  /// The white card around the map.
  Rect get where {
    final s = side;
    final above =
        tier.statusHeight +
        gap +
        (view == RoomStageView.sent ? sentCard : film.yearCardHeight) +
        gap;
    final below =
        gap + (view == RoomStageView.sent ? waitCard : tier.actionHeight);
    return Rect.fromLTRB(
      s.left,
      s.top + above,
      s.right,
      math.max(s.top + above + _whereFixed, s.bottom - below),
    );
  }

  @override
  Rect get map {
    if (view == RoomStageView.result) return film.photoRect;
    final c = where;
    final pad = tier.lightPadding;
    return Rect.fromLTRB(
      c.left + pad,
      c.top + pad + whereHeader + gap,
      c.right - pad,
      c.bottom - pad,
    );
  }

  @override
  Rect get mapOpen =>
      view == RoomStageView.result ? film.photoRect : film.enlargedMapRect;

  // ---- result --------------------------------------------------------------------

  double get skipHeight => low ? AppRoomSizes.skipLow : AppRoomSizes.skip;
  double get _roundBase =>
      low ? AppRoomSizes.roundCardLow : AppRoomSizes.roundCard;
  double get _rankFixed => 2 * tier.lightPadding + AppRoomSizes.rankHeader;

  double get _rankRoom => math.max(
    AppRoomSizes.rankRow,
    side.height -
        tier.statusHeight -
        _roundBase -
        2 * gap -
        _rankFixed -
        (skip ? skipHeight + gap : 0),
  );

  /// Room the rows do not need: it goes to the "this round" card, which then
  /// shows its two bars.
  double get _spare {
    final left = _rankRoom - rows * AppRoomSizes.rankRowMax;
    return left <= 0 ? 0 : math.max(left, AppRoomSizes.roundBars);
  }

  double get roundCard => _roundBase + _spare;
  double get roundHead => _roundBase;
  bool get roundBars => _spare > 0;

  /// Height of the round's score on leaves; 0 = no room for it.
  double get roundFlap {
    final room = _spare - AppRoomSizes.roundBars - AppSpacing.s14;
    return room < AppRoomSizes.roundFlapMin
        ? 0
        : math.min(room, AppRoomSizes.roundFlapMax);
  }

  double get rankRow =>
      math.max(AppRoomSizes.rankRow, (_rankRoom - _spare) / math.max(1, rows));

  /// The answer card over the map, one step smaller on low windows.
  double get answerWidth => math.min(
    low ? AppRoomSizes.answerCard - 60 : AppRoomSizes.answerCard,
    map.width - 3 * AppSizes.photoOverlayInset - AppSizes.photoControlHeight,
  );
}

/// Phone: the bar on top, then photo and controls, or map and ranking.
/// Sideways the two stand next to each other.
class RoomPhoneStage extends RoomStage {
  const RoomPhoneStage(
    super.window,
    super.view, {
    required this.insets,
    this.rows = 0,
    this.skip = false,
  });

  final EdgeInsets insets;
  final int rows;
  final bool skip;

  bool get landscape => window.height < AppRoomSizes.landscapeBelow;

  PhoneGuessMetrics get guess =>
      PhoneGuessMetrics.of(window, landscape: landscape);

  double get top => insets.top + AppSizes.phoneTopBarHeight;

  Size get _usable => insets.deflateSize(window);

  /// The controls' column: the whole width, or the right part sideways.
  Rect get column {
    if (landscape) {
      final w = PhoneResultMetrics.landscapeSide(_usable);
      return Rect.fromLTRB(
        window.width - insets.right - w,
        top,
        window.width - insets.right,
        window.height,
      );
    }
    final w = math.min(_usable.width, AppSizes.mobileContentMaxWidth);
    final left = insets.left + (_usable.width - w) / 2;
    return Rect.fromLTRB(left, panelTop, left + w, window.height);
  }

  double get sideInset => landscape ? AppSpacing.s12 : AppSizes.phoneSideInset;
  double get tabsGap =>
      landscape ? AppSizes.phoneTabsTopLandscape : AppSizes.phoneTabsTop;

  /// The tabs with the room around them.
  double get tabs =>
      AppSizes.minTouchTarget + 2 * AppSizes.phoneTabPadding + 2 * tabsGap;

  double get actionTop => landscape ? AppSpacing.s8 : AppSizes.phoneActionTop;
  double get actionBottom =>
      (landscape ? AppSizes.phoneActionTop : AppSizes.phoneActionBottom) +
      insets.bottom;
  double get actions => actionTop + AppSizes.phoneActionHeight + actionBottom;

  /// The navy panel under the photo (upright).
  double get panelTop => window.height - tabs - guess.contentHeight - actions;

  /// What stands under the tabs, the same for both.
  Rect get content {
    final c = column;
    return Rect.fromLTRB(
      c.left + sideInset,
      c.top + tabs,
      c.right - sideInset,
      window.height - actions,
    );
  }

  // ---- result ----------------------------------------------------------------------

  double get skipHeight =>
      landscape ? AppRoomSizes.skipLandscape : AppRoomSizes.skipPhone;

  /// The button with the room around it, or the lower edge without it.
  double get skipArea => skip
      ? AppSpacing.s8 +
            skipHeight +
            (landscape ? AppSpacing.s8 : AppSizes.phoneActionBottom) +
            insets.bottom
      : AppSpacing.s8 + insets.bottom;

  static const double _listPadding = AppSpacing.s6;

  double get _listRoom =>
      window.height -
      top -
      AppRoomSizes.answerStrip -
      skipArea -
      2 * _listPadding -
      (landscape ? 0 : window.height * AppRoomSizes.resultMapPhone);

  double get rankRow {
    final each = _listRoom / math.max(1, rows);
    return each.clamp(
      AppRoomSizes.rankRow,
      landscape ? AppRoomSizes.rankRowMax : AppRoomSizes.rankRowPhoneMax,
    );
  }

  /// Height the ranking gets; what the rows leave free goes to the map.
  double get rankList => landscape
      ? _listRoom + 2 * _listPadding
      : math.min(_listRoom, rows * rankRow) + 2 * _listPadding;

  @override
  Rect get map {
    if (view != RoomStageView.result) {
      return content.deflate(AppSizes.phoneMapCardPadding);
    }
    if (landscape) {
      return Rect.fromLTRB(insets.left, top, column.left, window.height);
    }
    return Rect.fromLTRB(
      0,
      top,
      window.width,
      window.height - skipArea - rankList - AppRoomSizes.answerStrip,
    );
  }

  @override
  Rect get mapOpen => view == RoomStageView.result
      ? map
      : Rect.fromLTRB(
          insets.left,
          top,
          window.width - insets.right,
          window.height,
        );
}
