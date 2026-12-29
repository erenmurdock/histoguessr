import 'package:flutter/material.dart';

import '../../../core/api/models/guess_models.dart';
import '../../../core/api/models/round_models.dart';
import '../../../core/format/score_format.dart';
import '../../../core/map/geo_point.dart';
import '../../../core/map/map_overlay.dart';
import '../../../core/map/player_pins.dart';
import '../../../core/widgets/room_guessed_strip.dart';
import '../../../core/widgets/room_ranking_list.dart';
import '../../../core/widgets/room_status_card.dart';
import '../../../core/widgets/room_waiting_tiles.dart';
import '../../../core/year/year_scale.dart';
import '../../../l10n/app_localizations.dart';
import '../../../l10n/game_error_l10n.dart';
import '../../../l10n/year_slider_labels_l10n.dart';
import '../room_state.dart';
import 'room_answer_text.dart';
import 'room_game_actions.dart';
import 'room_game_metrics.dart';
import 'room_ranking.dart';
import '../../../core/theme/app_room_theme.dart';

/// What both the desktop's and the phone's round pages write, made anew from
/// the state for every frame: nothing of a result is kept into the next round.
sealed class RoomRoundData {
  RoomRoundData(this.l, this.languageCode, this.room, RoomGamePhase phase)
    : faces = roomFaces(room, phase),
      roundCount = phase.roundCount;

  final AppLocalizations l;
  final String languageCode;
  final RoomActive room;
  final Map<int, RoomFace> faces;
  final int roundCount;

  int get round;
  RoundImage get image;
  RoomStageView get view;
  RoomClock clock({required bool phone});

  bool get lost => room.link == RoomLink.reconnecting;
  String get roundsSemantic => l.guessRoundBoxesSemantic(round, roundCount);
  String? get error =>
      room.actionError == null ? null : l.messageFor(room.actionError!);
  String points(int score) => formatScore(score, languageCode);
  String km(double distance) => formatScore(distance.round(), languageCode);
}

/// The open round, before and after my guess. There is nothing about the
/// answer in its phase.
class RoomPlayData extends RoomRoundData {
  RoomPlayData(
    AppLocalizations l,
    String languageCode,
    RoomActive room,
    this.phase,
  ) : draft = room.draft!,
      super(l, languageCode, room, phase);

  final PlayingPhase phase;
  final RoomDraft draft;

  @override
  int get round => phase.roundNumber;
  @override
  RoundImage get image => phase.image;

  @override
  RoomStageView get view => switch (draft.guess) {
    NotSent() || Sending() => RoomStageView.guessing,
    Sent() || TimeUp() => RoomStageView.sent,
  };

  bool get sending => draft.guess is Sending;
  bool get timeUp => draft.guess is TimeUp;

  int get year => switch (draft.guess) {
    Sending(:final guess) || Sent(:final guess) => guess.year,
    _ => draft.year,
  };

  GeoPoint? get pin => switch (draft.guess) {
    Sending(:final guess) || Sent(:final guess) => guess.point,
    TimeUp() => null,
    NotSent() => draft.pin,
  };

  /// The server's year, not the device's.
  int get maxYear => phase.startedAt.year;

  late final List<RoomFace> _here = [
    for (final f in faces.values)
      if (!f.left) f,
  ];
  late final Set<int> _done = {
    ...phase.submittedSeats,
    if (view == RoomStageView.sent) room.mySeat,
  };
  int get people => _here.length;
  int get done => _here.where((f) => _done.contains(f.seat)).length;

  late final List<RoomGuessFace> strip = [
    for (final f in _here)
      RoomGuessFace(
        seat: f.seat,
        avatarId: f.avatarId,
        guessed: _done.contains(f.seat),
        connected: f.connected,
        semanticLabel: l.roomFaceSemantic(
          f.name,
          _done.contains(f.seat) ? l.roomGuessedWord : _status(f),
        ),
      ),
  ];

  late final List<RoomWaitingPerson> waiting = [
    for (final f in _here)
      if (!_done.contains(f.seat))
        (
          seat: f.seat,
          avatarId: f.avatarId,
          name: f.name,
          status: _status(f),
          connected: f.connected,
        ),
  ];

  String _status(RoomFace f) =>
      f.connected ? l.roomThinking : l.roomNoConnection;

  String get guessedSemantic => l.roomGuessedSemantic(done, people);

  int get seconds => room.secondsLeft ?? 0;
  bool get urgent => seconds <= AppRoomSizes.urgentSeconds;
  String get timeSemantic => l.guessTimeSemantic(seconds ~/ 60, seconds % 60);

  @override
  RoomClock clock({required bool phone}) => RoomClock(
    label: l.roomClock,
    text: roomClockText(seconds),
    semanticLabel: timeSemantic,
    urgent: urgent,
    phone: phone,
  );

  /// Era word of the sent year; null for the usual years after Christ.
  String? get sentEra => displayYear(year).era == YearEra.bc ? l.eraBc : null;
  String get sentYear => '${displayYear(year).number}';
  String get yearSemantic =>
      l.guessYearFlapSemantic(l.yearSliderLabels.format(year));
}

/// The result of a round.
class RoomResultData extends RoomRoundData {
  RoomResultData(
    AppLocalizations l,
    String languageCode,
    RoomActive room,
    this.phase,
  ) : super(l, languageCode, room, phase);

  final ResultPhase phase;

  @override
  int get round => phase.roundNumber;
  @override
  RoundImage get image => phase.image;
  @override
  RoomStageView get view => RoomStageView.result;

  late final RoomAnswerText? answer = phase.answer == null
      ? null
      : RoomAnswerText.of(l, languageCode, phase.answer!);

  late final RoomResult? mine = phase.results
      .where((r) => r.seat == room.mySeat)
      .firstOrNull;
  int? get myRank =>
      phase.standings.where((s) => s.seat == room.mySeat).firstOrNull?.rank;

  bool get canSkip =>
      room.canSkip && room.busy == null && room.link == RoomLink.online;

  @override
  RoomClock clock({required bool phone}) {
    final seconds = room.secondsLeft ?? 0;
    final label = round >= roundCount ? l.roomNextFinish : l.roomNext;
    return RoomClock(
      label: label,
      text: roomClockText(seconds),
      semanticLabel: l.roomNextSemantic(label, seconds),
      phone: phone,
    );
  }

  int get myPoints => mine?.roundScore ?? 0;
  String get myHeadline =>
      myPoints > 0 ? l.roomRoundPoints(points(myPoints)) : l.roomRoundNoPoints;

  /// "2 yıl fark, 523 km uzakta".
  String get myDetail {
    final r = mine;
    if (r?.guess == null) return l.guessNoGuessShort;
    return [?myYearNote, ?myPlaceNote].join(', ');
  }

  String? get myYearNote {
    final error = mine?.yearError;
    final a = phase.answer;
    if (mine?.guess == null) return l.guessNoGuessShort;
    if (error == null) return null;
    if (error > 0) return l.guessYearsOffShort(error.round());
    return a == null || a.yearMin == a.yearMax
        ? l.guessExactHitShort
        : l.guessInRangeShort;
  }

  String? get myPlaceNote {
    if (mine?.guess == null) return l.guessNoGuessShort;
    final d = mine?.distanceKm;
    return d == null ? null : l.guessDistanceAwayShort(km(d));
  }

  /// Seats of the closest guess; the first one's avatar is drawn.
  List<RoomFace> get closest => [
    for (final seat in phase.closestSeats) ?faces[seat],
  ];

  bool get nobodyGuessed => phase.results.every((r) => r.guess == null);

  /// Null when the distances are not known (no answer row).
  String? get closestText {
    if (nobodyGuessed) return l.roomNobodyGuessed;
    final people = closest;
    final distance = people.isEmpty
        ? null
        : phase.results
              .where((r) => r.seat == people.first.seat)
              .firstOrNull
              ?.distanceKm;
    if (distance == null) return null;
    final d = km(distance);
    return switch (people.length) {
      1 => l.roomClosestOne(people[0].name, d),
      2 => l.roomClosestTwo(people[0].name, people[1].name, d),
      final n => l.roomClosestMany(n, d),
    };
  }

  late final List<RoomRankingEntry> ranking = [
    for (final r in rankAfterRound(room, phase))
      RoomRankingEntry(
        seat: r.face.seat,
        rank: r.rank,
        name: r.face.name,
        avatarId: r.face.avatarId,
        note: _note(r),
        moved: r.moved,
        gained: '+${points(r.gained)}',
        total: points(r.total),
        isMe: r.face.isMe,
        faded: !r.face.here,
        semanticLabel: [
          l.roomRowSemantic(
            r.rank,
            r.face.name,
            points(r.gained),
            points(r.total),
          ),
          ?_note(r),
          ?_movedText(r.moved),
        ].join(', '),
      ),
  ];

  String? _note(RoomRankRow r) {
    final distance = r.distanceKm;
    final where = !r.guessed
        ? l.guessNoGuessShort
        : distance == null
        ? null
        : l.guessMobileKm(km(distance));
    final status = r.face.left
        ? l.roomGone
        : !r.face.connected
        ? l.roomNoConnection
        : null;
    final text = [?status, ?where].join(' · ');
    return text.isEmpty ? null : text;
  }

  String? _movedText(int? moved) => switch (moved) {
    null => null,
    0 => l.roomMovedNone,
    > 0 => l.roomMovedUp(moved),
    _ => l.roomMovedDown(-moved),
  };

  /// Everybody's pins, the closest first; without a guess only the right
  /// place; without an answer only the guesses.
  GuessMapOverlay overlay({required bool phone}) {
    final a = phase.answer;
    final text = answer;
    final correctLabel = text == null
        ? null
        : phone
        ? text.place ?? text.years ?? text.title
        : [?text.place, text.years ?? _years(a!)].join(' · ');
    final guessed = [
      for (final r in phase.results)
        if (r.guess != null && faces[r.seat] != null) r,
    ]..sort((x, y) => (x.distanceKm ?? 0).compareTo(y.distanceKm ?? 0));
    if (guessed.isEmpty) {
      return a == null
          ? const GuessMapOverlay()
          : buildMapOverlay(
              result: WhereResult(correct: a.point, correctLabel: correctLabel),
            );
    }
    return GuessMapOverlay(
      correct: a?.point,
      correctLabel: correctLabel,
      players: [
        for (final r in guessed)
          PlayerPin(
            seat: r.seat,
            point: r.guess!.point,
            avatarId: faces[r.seat]!.avatarId,
            label: [
              faces[r.seat]!.name,
              if (r.distanceKm case final d?) l.guessMobileKm(km(d)),
            ].join(' · '),
            shortLabel: r.distanceKm == null
                ? null
                : l.guessMobileKm(km(r.distanceKm!)),
            isMe: r.seat == room.mySeat,
            faded: faces[r.seat]!.left,
          ),
      ],
    );
  }

  String _years(RoundAnswer a) =>
      formatYearRange(a.yearMin, a.yearMax, bcLabel: l.eraBc, adLabel: l.eraAd);
}

/// Width of [text] on one line.
double roomTextWidth(String text, TextStyle style) {
  final p = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();
  final width = p.width;
  p.dispose();
  return width;
}
