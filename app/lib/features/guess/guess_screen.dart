import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/game_error.dart';
import '../../core/api/models/guess_models.dart';
import '../../core/format/score_format.dart';
import '../../core/map/caption_layout.dart';
import '../../core/map/coordinate_format.dart';
import '../../core/map/geo_point.dart';
import '../../core/map/guess_map.dart';
import '../../core/map/map_overlay.dart';
import '../../core/layout/form_factor.dart';
import '../../core/map/nearest_place.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_sizes.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/theme/card_density.dart';
import '../../core/game/game_rules.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/auth_header_action.dart';
import '../../core/widgets/app_icon_button.dart';
import '../../core/widgets/brand_logo.dart';
import '../../core/widgets/answer_card.dart';
import '../../core/widgets/enlarged_map_frame.dart';
import '../../core/storage/image_variant.dart';
import '../../core/year/answer_title.dart';
import '../../core/widgets/developing_photo.dart';
import '../../core/widgets/fade_slide_in.dart';
import '../../core/widgets/film_frame.dart';
import '../../core/widgets/film_slide.dart';
import '../../core/widgets/guess_side_panel.dart';
import '../../core/map/map_fit.dart';
import '../../core/widgets/photo_overlay_box.dart';
import '../../core/widgets/photo_stage.dart';
import '../../core/widgets/score_gain_badge.dart';
import '../../core/widgets/image_kind_badge.dart';
import '../../core/widgets/phone_action_row.dart';
import '../../core/widgets/phone_top_bar.dart';
import '../../core/widgets/timeline_bar.dart';
import '../../core/widgets/story_card.dart';
import '../../core/widgets/tour_help_button.dart';
import '../../core/widgets/where_card.dart';
import '../../core/widgets/where_map_box.dart';
import '../../core/widgets/zoomable_photo.dart';
import '../../core/year/timeline_layout.dart';
import '../../core/year/year_scale.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/game_error_l10n.dart';
import '../../l10n/story_labels_l10n.dart';
import '../../l10n/where_card_labels_l10n.dart';
import '../../l10n/year_slider_labels_l10n.dart';
import '../../l10n/zoomable_photo_labels_l10n.dart';
import '../onboarding/onboarding_controller.dart';
import '../onboarding/onboarding_steps.dart';
import '../onboarding/onboarding_tour.dart';
import '../game_over/game_over_view.dart';
import '../game_over/open_story_source.dart';
import 'desktop/desktop_metrics.dart';
import 'desktop/hints_panel.dart';
import 'guess_controller.dart';
import 'guess_providers.dart';
import 'hints_block.dart';
import 'guess_state.dart';
import 'result_animation.dart';
import 'mobile/mobile_guess_view.dart';
import 'mobile/mobile_hints_sheet.dart';
import 'mobile/phone_metrics.dart';
import 'mobile/phone_result_view.dart';

part 'desktop/guess_screen_desktop.dart';
part 'mobile/guess_screen_mobile.dart';

/// Guess screen (`/oyun/:gameId`): photo, year slider, map, hints, countdown.
class GuessScreen extends ConsumerStatefulWidget {
  const GuessScreen({super.key, required this.gameId, this.debugDensity});

  final String gameId;

  /// Tests only: forces a density level instead of picking it by the window
  /// height (used to measure the tiers).
  @visibleForTesting
  final CardDensity? debugDensity;

  @override
  ConsumerState<GuessScreen> createState() => _GuessScreenState();
}

class _GuessScreenState extends ConsumerState<GuessScreen>
    with TickerProviderStateMixin {
  /// Place text of the current pin, reported by the map card (read by the
  /// enlarged map panel's Semantics value).
  String? _place;
  int _placeLookup = 0;

  /// Desktop hints panel (A12.2) folded; back open on every new round.
  bool _hintsCollapsed = false;
  String? _hintsCollapsedRound;

  /// Result: the hint cards panel over the photo is open (the answer
  /// card's "İpuçları" button).
  bool _resultHintsOpen = false;

  // Enlarged map (A12.2, desktop): it opens from its slot in the side column
  // over the photo. One map instance: the GlobalKey moves the same
  // WhereMapBox between the slot and the enlarged frame.
  bool _mapOpen = false;
  bool _mapClosing = false;
  Rect? _mapFromRect;
  final GlobalKey _pageKey = GlobalKey(debugLabel: 'desktop-page');
  final GlobalKey _mapSlotKey = GlobalKey(debugLabel: 'map-slot');
  final GlobalKey _mapKey = GlobalKey(debugLabel: 'where-map');

  /// Phone map key, one per round: within a round the map moves between the
  /// tabs and the result view as one instance; a new round builds a new map
  /// (moving the map from the result view straight into the hidden
  /// [Offstage] "Where?" tab trips the framework's semantics geometry
  /// assertion; before A12.3 the loading page rebuilt it every round too).
  final Map<String, GlobalKey> _phoneMapKeys = {};

  GlobalKey _phoneMapKey(String roundId) {
    final key = _phoneMapKeys[roundId];
    if (key != null) return key;
    _phoneMapKeys
      ..clear()
      ..[roundId] = GlobalKey(debugLabel: 'phone-map-$roundId');
    return _phoneMapKeys[roundId]!;
  }

  final GuessMapController _mapController = GuessMapController();
  final FocusNode _expandFocus = FocusNode(debugLabel: 'expand-map');

  // Round result (A5.4, A12.3): one animation drives the sequence (cards,
  // score leaves, bars, line, answer pin, total); place names for the two
  // pin captions are looked up on the map once it is done.
  late final ResultAnimation _resultAnim = ResultAnimation(this);
  final FocusNode _nextFocus = FocusNode(debugLabel: 'next-round');
  String? _guessPlace;
  String? _correctPlace;
  int _placeToken = 0;

  /// Steps of the result sequence that change widgets (set by the
  /// animation's listener, a rebuild only when one flips).
  bool _scoreTurned = true;
  bool _totalTurned = true;

  /// "+945" beside the total (A12.3).
  bool _gainShown = false;

  /// Set while a Space/Enter that skipped the sequence is still being
  /// delivered: the focused "Next round" must not take the same key press.
  bool _skipKeyPending = false;

  // Next round (A12.3): the film slides while `start_round` is in flight.
  late final AnimationController _slide = AnimationController(
    vsync: this,
    duration: AppMotion.filmSlide,
  );
  late final CurvedAnimation _slideCurve = CurvedAnimation(
    parent: _slide,
    curve: AppMotion.filmSlideCurve,
  );

  /// The result the strip is leaving; null = no slide.
  GuessState? _slideFrom;

  /// The frame is sliding back after a failed `start_round`: only this
  /// "dismissed" ends the slide.
  bool _slideBack = false;

  /// The round that came in by a slide: its cards fade in, a cover fades
  /// off the map.
  String? _enteredRound;

  /// The round whose map still shows the previous result until the map has
  /// cleared it (A12.3: with or without the slide).
  String? _coverRound;

  /// Year shown while the year board runs to the new round's start year
  /// (null = the controller's year).
  final ValueNotifier<int?> _spinYear = ValueNotifier<int?>(null);
  Timer? _spinTimer;

  // Mobile hints sheet (A9.1a): the sheet's own context, kept so the screen
  // can close exactly this sheet when the round moves on.
  BuildContext? _sheetContext;
  NavigatorState? _sheetNavigator;
  bool _sheetReadOnly = false;

  // First-game tour (A11.0b): a visual layer only, it never touches the game
  // controller. The keys mark the real widgets the steps point at.
  bool _tourOpen = false;
  bool _tourAutoDecided = false;
  final GlobalKey _tourPhotoKey = GlobalKey(debugLabel: 'tour-photo');
  final GlobalKey _tourMapKey = GlobalKey(debugLabel: 'tour-map');
  final GlobalKey _tourPlaceTabKey = GlobalKey(debugLabel: 'tour-place-tab');

  /// The phone layout is on screen (set in build).
  bool _phoneLayout = false;
  final GlobalKey _tourYearKey = GlobalKey(debugLabel: 'tour-year');
  final GlobalKey _tourSubmitKey = GlobalKey(debugLabel: 'tour-submit');
  final FocusNode _helpFocus = FocusNode(debugLabel: 'tour-help');

  GuessController get _controller =>
      ref.read(guessControllerProvider(widget.gameId).notifier);

  GuessState get _state => ref.read(guessControllerProvider(widget.gameId));

  @override
  void initState() {
    super.initState();
    _resultAnim.controller
      ..addListener(_pushResultProgress)
      ..addListener(_onResultTick)
      ..addStatusListener(_onResultStatus);
    _slide.addStatusListener(_onSlideStatus);
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeAutoOpenTour());
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    _stopSpin();
    _spinYear.dispose();
    _slideCurve.dispose();
    _slide.dispose();
    _placeToken++;
    _resultAnim.dispose();
    _nextFocus.dispose();
    _expandFocus.dispose();
    _helpFocus.dispose();
    _closeHintsSheet();
    super.dispose();
  }

  bool get _inAnsweredResult =>
      _state.phase == GuessPhase.result && _state.result != null;

  void _pushResultProgress() {
    if (!_inAnsweredResult) return;
    _mapController.setResultProgress(
      line: _resultAnim.line.value,
      reveal: _resultAnim.reveal.value,
    );
  }

  void _onResultStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && _inAnsweredResult) {
      _resolveResultPlaces();
    }
  }

  /// The result view appeared: start the sequence (or show the end state at
  /// once: reduced motion, the time-up view, a result restored by a page
  /// reload) and move the focus to "Next round".
  void _onResultShown(GuessState next) {
    _placeToken++;
    final play =
        next.result != null &&
        !next.resultRestored &&
        !AppMotion.reduce(context);
    setState(() {
      _guessPlace = null;
      _correctPlace = null;
      _gainShown = false;
      _scoreTurned = !play;
      _totalTurned = !play;
    });
    if (!play) {
      _mapController.setResultProgress(line: 1, reveal: 1);
      _resultAnim.finish();
    } else {
      _mapController.setResultProgress(line: 0, reveal: 0);
      _resultAnim.start(reduceMotion: false);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _nextFocus.requestFocus();
    });
  }

  void _onResultLeft() {
    _placeToken++;
    _resultAnim.finish();
    _mapController.setResultProgress(line: 1, reveal: 1);
    setState(() {
      _guessPlace = null;
      _correctPlace = null;
      _gainShown = false;
      _scoreTurned = true;
      _totalTurned = true;
    });
  }

  // ---- result sequence (A12.3) ----------------------------------------------

  void _onResultTick() {
    if (!mounted) return;
    final score = _resultAnim.scoreTurned;
    final total = _resultAnim.totalTurned;
    if (score == _scoreTurned && total == _totalTurned) return;
    final s = _state;
    final gain =
        total &&
        !_totalTurned &&
        !_resultAnim.instant &&
        s.phase == GuessPhase.result &&
        !s.resultRestored &&
        (s.result?.score.roundScore ?? 0) > 0;
    setState(() {
      _scoreTurned = score;
      _totalTurned = total;
      if (gain) _gainShown = true;
      if (_resultAnim.instant) _gainShown = false;
    });
  }

  /// A tap, Space or Enter during the sequence: everything at its end at
  /// once, "+945" goes.
  void _skipResult() {
    if (!_resultAnim.running) return;
    _resultAnim.finish();
    setState(() {
      _scoreTurned = true;
      _totalTurned = true;
      _gainShown = false;
    });
  }

  /// Space/Enter skips the sequence only when the result screen itself is in
  /// front (no dialog, sheet, enlarged map or tour) and no text field or
  /// other button holds the focus (D6).
  bool _onHardwareKey(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.space &&
        key != LogicalKeyboardKey.enter &&
        key != LogicalKeyboardKey.numpadEnter) {
      return false;
    }
    if (!mounted || !_resultAnim.running) return false;
    if (_mapOpen || _tourOpen || _sheetContext != null) return false;
    if (!(ModalRoute.isCurrentOf(context) ?? true)) return false;
    final focus = FocusManager.instance.primaryFocus;
    final free =
        focus == null ||
        identical(focus, _nextFocus) ||
        focus is FocusScopeNode;
    if (!free) return false;
    _skipResult();
    // The focus system still gets this key after the keyboard handlers;
    // the button it may activate ignores it (the next press moves on).
    _skipKeyPending = true;
    scheduleMicrotask(() => _skipKeyPending = false);
    return true;
  }

  /// Total score on the boards: during the sequence of a live result the
  /// previous total, until the total turns (a restored result never shows
  /// the old one, not even for a frame).
  int _shownTotal(GuessState s) {
    final total = s.game?.totalScore ?? 0;
    final r = s.result;
    if (s.phase != GuessPhase.result ||
        r == null ||
        s.resultRestored ||
        _totalTurned) {
      return total;
    }
    return math.max(0, total - r.score.roundScore);
  }

  /// Last seconds of a timed round (A12.3).
  bool _urgent(Duration? remaining) =>
      remaining != null &&
      _GuessScreenState._seconds(remaining) <= AppMotion.urgentSeconds;

  /// A result card fades and rises in with the sequence (A12.3; at once
  /// when it is skipped or restored).
  Widget _resultCardIn(Widget child) => FadeTransition(
    opacity: _resultAnim.cards,
    child: AnimatedBuilder(
      animation: _resultAnim.cards,
      child: child,
      builder: (context, child) => Transform.translate(
        offset: Offset(
          0,
          (1 - _resultAnim.cards.value) * AppMotion.cardsInRise,
        ),
        child: child,
      ),
    ),
  );

  void _hideGain() {
    if (mounted && _gainShown) setState(() => _gainShown = false);
  }

  /// "+945" for the badge.
  String _gainText(String lang, GuessState s) =>
      '+${formatScore(s.result?.score.roundScore ?? 0, lang)}';

  // ---- next round: film slide (A12.3) ----------------------------------------

  /// "Next round" / "See results": skips a running sequence; the film starts
  /// sliding at once while `start_round` goes out (neither waits).
  void _onNextPressed() {
    if (_skipKeyPending) {
      _skipKeyPending = false;
      return;
    }
    final s = _state;
    if (s.phase != GuessPhase.result || s.advancing) return;
    if (_resultAnim.running) _skipResult();
    final slides =
        s.round != null &&
        !s.isLastRound &&
        s.game?.status != 'completed' &&
        !AppMotion.reduce(context);
    if (slides) {
      // Back to 0 BEFORE the slide is marked: after a finished transition
      // the controller is "completed", and resetting it reports "dismissed",
      // which [_onSlideStatus] would read as "went back" and drop the slide
      // (it then played only from round 1 to 2).
      _slideBack = false;
      _slide.value = 0;
      setState(() => _slideFrom = s);
      _slide.forward();
    }
    unawaited(_controller.nextRound());
  }

  void _onSlideStatus(AnimationStatus status) {
    if (!mounted || _slideFrom == null) return;
    if (status == AnimationStatus.dismissed && _slideBack) {
      _slideBack = false;
      setState(() => _slideFrom = null); // went back after an error
    } else if (status == AnimationStatus.completed &&
        _state.round?.roundId != _slideFrom!.round?.roundId) {
      setState(() => _slideFrom = null); // the new round is in place
    }
  }

  void _endSlide() {
    _slideBack = false;
    _slide.stop();
    _slide.value = 0;
    _slideFrom = null;
  }

  /// Year board of the new round: from the last guess to the start year in a
  /// few quick steps; any touch of the year controls ends it.
  void _startSpin(int from, int to) {
    _stopSpin();
    if (from == to || AppMotion.reduce(context)) return;
    final steps = [
      for (var k = 1; k <= AppMotion.yearSpinSteps; k++)
        (from + (to - from) * k / AppMotion.yearSpinSteps).round(),
    ];
    var i = 0;
    _spinYear.value = from;
    _spinTimer = Timer.periodic(AppMotion.yearSpinStep, (t) {
      if (!mounted || i >= steps.length) {
        _stopSpin();
        return;
      }
      _spinYear.value = steps[i++];
      if (i >= steps.length) _stopSpin();
    });
  }

  void _stopSpin() {
    _spinTimer?.cancel();
    _spinTimer = null;
    if (_spinYear.value != null) _spinYear.value = null;
  }

  void _onRoundChange(GuessState? prev, GuessState next) {
    final newRound =
        next.round != null && prev?.round?.roundId != next.round?.roundId;
    final from = _slideFrom;
    if (newRound) {
      _coverRound = prev?.phase == GuessPhase.result
          ? next.round!.roundId
          : null;
    }
    if (newRound && from != null) {
      _enteredRound = next.round!.roundId;
      _startSpin(from.result?.guess?.year ?? from.year, next.year);
      if (_slide.isCompleted) setState(() => _slideFrom = null);
    } else if (newRound) {
      _enteredRound = null;
      _stopSpin();
    }
    // start_round failed during the slide: the frame goes back.
    if (from != null &&
        prev?.advancing == true &&
        !next.advancing &&
        next.phase == GuessPhase.result) {
      if (AppMotion.reduce(context)) {
        setState(_endSlide);
      } else {
        _slideBack = true;
        _slide.animateBack(0, duration: AppMotion.filmSlideBack);
      }
    }
    if (from != null &&
        next.phase != GuessPhase.result &&
        next.phase != GuessPhase.playing &&
        next.phase != GuessPhase.submitting) {
      setState(_endSlide);
    }
    if (_spinYear.value != null &&
        (prev?.year != next.year && !newRound ||
            next.phase != GuessPhase.playing)) {
      _stopSpin();
    }
  }

  /// Names of the two points from the map's place labels (the logic of the
  /// small "Where?" card, A5.2b: `placesNear` + `pickNearestPlace`, worded
  /// "X civarı" / "En yakın: X"); the answer's own server label is preferred
  /// for the correct pin. The map answers only once its camera stopped; if it
  /// still finds nothing (labels not drawn yet) the lookup is retried twice.
  Future<void> _resolveResultPlaces() async {
    final r = _state.result;
    if (r == null || !mounted) return;
    final lang = Localizations.localeOf(context).languageCode;
    final wl = AppLocalizations.of(context).whereLabels;
    final token = ++_placeToken;

    Future<String?> nameAt(GeoPoint p) async {
      final attempts = 1 + ref.read(placeLookupRetriesProvider);
      for (var attempt = 0; attempt < attempts; attempt++) {
        final candidates = await _mapController.placesNear(p);
        if (!mounted || token != _placeToken) return null;
        final place = pickNearestPlace(p, candidates, languageCode: lang);
        if (place != null) {
          return place.near
              ? wl.nearPlace(place.name)
              : wl.nearestPlace(place.name);
        }
        if (attempt == attempts - 1) break;
        await Future<void>.delayed(const Duration(milliseconds: 1200));
        if (!mounted || token != _placeToken) return null;
      }
      return null;
    }

    final guessPoint = r.guess?.point;
    final serverLabel = lang == 'tr'
        ? r.answer.locationLabelTr
        : r.answer.locationLabelEn;
    final hasServerLabel = serverLabel != null && serverLabel.trim().isNotEmpty;
    final correctName = hasServerLabel
        ? serverLabel
        : await nameAt(r.answer.point);
    if (!mounted || token != _placeToken) return;
    if (correctName != _correctPlace) {
      setState(() => _correctPlace = correctName);
    }
    if (guessPoint != null) {
      final guessName = await nameAt(guessPoint);
      if (!mounted || token != _placeToken) return;
      setState(() => _guessPlace = guessName);
    }
  }

  // ---- first-game tour (A11.0b) ---------------------------------------------

  /// Opens the tour by itself once, when the flag says it was never seen and
  /// the round has no time limit. A timed round (the Daily, a timed Free Play)
  /// keeps running on the server while the tour is open, so there it only
  /// highlights the "How to play?" button; nothing is written then.
  void _maybeAutoOpenTour() {
    if (!mounted || _tourOpen || _tourAutoDecided) return;
    final seen = ref.read(onboardingSeenProvider);
    final s = _state;
    if (seen == null || s.phase != GuessPhase.playing || s.round == null) {
      return; // not decidable yet
    }
    _tourAutoDecided = true;
    if (!seen && s.round!.deadlineAt == null) setState(() => _tourOpen = true);
  }

  void _openTour() {
    if (_tourOpen || _state.phase != GuessPhase.playing) return;
    setState(() => _tourOpen = true);
  }

  /// Skip, Start, Esc or the round moving on: the tour counts as seen.
  void _closeTour() {
    if (!_tourOpen) return;
    setState(() => _tourOpen = false);
    unawaited(ref.read(onboardingSeenProvider.notifier).markSeen());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _helpFocus.requestFocus();
    });
  }

  /// "How to play?" button (guessing only); pulses while the tour is unseen.
  Widget? _helpButton(
    AppLocalizations l,
    GuessState s, {
    bool compact = false,
    bool overPhoto = false,
  }) {
    if (s.round == null ||
        (s.phase != GuessPhase.playing && s.phase != GuessPhase.submitting)) {
      return null;
    }
    return TourHelpButton(
      label: l.tourHelpButton,
      onPressed: _openTour,
      focusNode: _helpFocus,
      compactHeight: compact,
      overPhoto: overPhoto,
      highlight: ref.watch(onboardingSeenProvider) == false && !_tourOpen,
    );
  }

  /// The page with the tour layer on top. The page keeps its place in the
  /// Stack, so the map's platform view is never rebuilt when the tour opens.
  Widget _withTour(AppLocalizations l, Widget page) {
    return Stack(
      fit: StackFit.expand,
      children: [
        page,
        if (_tourOpen)
          Positioned.fill(
            child: OnboardingTourOverlay(
              steps: [
                TourStep(
                  target: _tourPhotoKey,
                  title: l.tourStep1Title,
                  body: l.tourStep1Body,
                ),
                TourStep(
                  // Phone: the "Nerede?" tab (the map itself is offstage
                  // while the "Ne zaman?" tab is open).
                  target: _phoneLayout ? _tourPlaceTabKey : _tourMapKey,
                  title: l.tourStep2Title,
                  body: l.tourStep2Body,
                ),
                TourStep(
                  target: _tourYearKey,
                  title: l.tourStep3Title,
                  body: l.tourStep3Body,
                ),
                TourStep(
                  target: _tourSubmitKey,
                  title: l.tourStep4Title,
                  body: l.tourStep4Body,
                ),
              ],
              onClose: _closeTour,
            ),
          ),
      ],
    );
  }

  /// Rectangle of the map's slot in the side column, in the page's
  /// coordinates (where the enlarged map opens from and closes to).
  Rect? _mapSlotRect() {
    final slot = _mapSlotKey.currentContext?.findRenderObject() as RenderBox?;
    final page = _pageKey.currentContext?.findRenderObject() as RenderBox?;
    if (slot == null || page == null || !slot.hasSize) return null;
    return slot.localToGlobal(Offset.zero, ancestor: page) & slot.size;
  }

  void _openMap() {
    if (_mapOpen && !_mapClosing) return;
    setState(() {
      _mapFromRect = _mapSlotRect();
      _mapOpen = true;
      _mapClosing = false;
    });
  }

  /// Second press of the button or Esc: the map shrinks back to its slot,
  /// then the focus returns to the enlarge button.
  void _closeMap() {
    if (!_mapOpen || _mapClosing) return;
    setState(() {
      _mapFromRect = _mapSlotRect() ?? _mapFromRect;
      _mapClosing = true;
    });
  }

  void _finishCloseMap() {
    if (!mounted || !_mapOpen) return;
    setState(() {
      _mapOpen = false;
      _mapClosing = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _expandFocus.requestFocus();
    });
  }

  void _setResultHintsOpen(bool open) =>
      setState(() => _resultHintsOpen = open);

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final s = ref.watch(guessControllerProvider(widget.gameId));

    // Submitting (by hand or by the countdown), the result or a new round
    // always closes the enlarged map.
    ref.listen(guessControllerProvider(widget.gameId), (prev, next) {
      final newRound =
          next.round != null && prev?.round?.roundId != next.round?.roundId;
      if ((prev?.phase != next.phase || newRound) && _mapOpen) {
        setState(() {
          _mapOpen = false;
          _mapClosing = false;
        });
      }
      if (_sheetContext != null) {
        final stillValid = _sheetReadOnly
            ? next.phase == GuessPhase.result && !newRound
            : next.phase == GuessPhase.playing && !newRound;
        if (!stillValid) _closeHintsSheet();
      }
      if (next.phase == GuessPhase.result || next.phase == GuessPhase.loading) {
        _mapController.savedCamera = null;
      }
      if (prev?.pin != next.pin || newRound) _resolvePinPlace(next.pin);
      _onRoundChange(prev, next);
      if (_tourOpen && next.phase != GuessPhase.playing) _closeTour();
      _maybeAutoOpenTour();
      // A new round opens on the game's region (or the world), not where the
      // previous round's map was left (the one map instance lives on).
      if (newRound) _mapController.resetCamera();
      if (next.phase == GuessPhase.result && prev?.phase != GuessPhase.result) {
        _onResultShown(next);
      } else if (prev?.phase == GuessPhase.result &&
          next.phase != GuessPhase.result) {
        _onResultLeft();
      }
    });
    ref.listen(onboardingSeenProvider, (_, _) => _maybeAutoOpenTour());
    // Phones and small tablets (and phones held sideways): the mobile play
    // screens (A9.1a). Loading, failure and the game-over view keep the
    // regular page below.
    final form = GuessFormFactor.of(context);
    _phoneLayout = form.isMobile;
    if (form.isMobile &&
        s.round != null &&
        (s.phase == GuessPhase.playing ||
            s.phase == GuessPhase.submitting ||
            s.phase == GuessPhase.result)) {
      return _withTour(l, _mobileScaffold(context, l, lang, s, form));
    }
    // Desktop guessing and round result (A12.2): film column + side cards.
    if (s.round != null &&
        (s.phase == GuessPhase.playing ||
            s.phase == GuessPhase.submitting ||
            s.phase == GuessPhase.result)) {
      return _withTour(l, _desktopScreen(context, l, lang, s));
    }

    // Loading, failure and the game-over view: the regular page.
    final sidePadding =
        AppSizes.screenSizeForWidth(MediaQuery.sizeOf(context).width) ==
            ScreenSize.compact
        ? AppSizes.pagePaddingMobile
        : AppSizes.pagePaddingDesktop;
    return _withTour(
      l,
      Scaffold(
        backgroundColor: AppColors.background,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(l, lang, s),
            Expanded(
              child: SingleChildScrollView(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: AppSizes.maxContentWidth,
                    ),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        sidePadding,
                        AppSpacing.s20,
                        sidePadding,
                        AppSizes.pagePaddingDesktop,
                      ),
                      child: _body(context, l, lang, s),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---- header -------------------------------------------------------------

  Widget _header(AppLocalizations l, String lang, GuessState s) {
    final meta = s.meta;
    final String? subtitle;
    if (meta == null) {
      subtitle = null;
    } else if (meta.isDaily && meta.dailyDate != null) {
      final date = DateTime.tryParse(meta.dailyDate!);
      subtitle = date == null
          ? l.guessSubtitleFree
          : l.guessSubtitleDaily(date);
    } else {
      subtitle = l.guessSubtitleFree;
    }
    return AppHeader(
      trailingSpacing: AppSpacing.s12,
      // Wrap: on a narrow screen the subtitle drops under the logo.
      leading: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.s12,
        runSpacing: AppSpacing.s4,
        children: [
          const BrandLogo(),
          if (subtitle != null)
            Text(
              subtitle,
              style: AppTextStyles.labelSmall.copyWith(
                fontWeight: FontWeight.w500,
                color: AppColors.textMuted,
              ),
            ),
        ],
      ),
      trailing: [
        // Sign-in only on the game-over page (never while playing).
        if (s.phase == GuessPhase.finished) const AuthHeaderAction(),
      ],
    );
  }

  static int _seconds(Duration d) => (d.inMilliseconds + 999) ~/ 1000;

  void _toggleHintsPanel() =>
      setState(() => _hintsCollapsed = !_hintsCollapsed);

  /// "0:48" for the time flaps (A12.2).
  static String _minuteText(Duration d) {
    final total = _seconds(d);
    return '${total ~/ 60}:${(total % 60).toString().padLeft(2, '0')}';
  }

  /// Place name of the guessing pin for the corner map card (A12.2; the
  /// small "Where?" card's lookup, A5.2b).
  Future<void> _resolvePinPlace(GeoPoint? pin) async {
    final token = ++_placeLookup;
    if (pin == null) {
      if (_place != null) setState(() => _place = null);
      return;
    }
    final lang = Localizations.localeOf(context).languageCode;
    final wl = AppLocalizations.of(context).whereLabels;
    final candidates = await _mapController.placesNear(pin);
    if (!mounted || token != _placeLookup) return;
    final place = pickNearestPlace(pin, candidates, languageCode: lang);
    final text = place == null
        ? null
        : place.near
        ? wl.nearPlace(place.name)
        : wl.nearestPlace(place.name);
    if (text != _place) setState(() => _place = text);
  }

  // ---- body ---------------------------------------------------------------

  Widget _body(
    BuildContext context,
    AppLocalizations l,
    String lang,
    GuessState s,
  ) {
    switch (s.phase) {
      case GuessPhase.failed:
        return _CenteredCard(
          child: _FailedView(
            message: s.error == null ? '' : l.messageFor(s.error!),
            retryLabel: l.guessRetry,
            onRetry: _controller.load,
          ),
        );
      case GuessPhase.finished:
        return GameOverView(
          key: ValueKey('game-over-${widget.gameId}'),
          gameId: widget.gameId,
          onNotFinished: _controller.load,
        );
      case GuessPhase.loading:
        return _CenteredCard(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: AppSizes.icon18,
                height: AppSizes.icon18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: AppSpacing.s12),
              Text(l.guessLoading, style: AppTextStyles.body),
            ],
          ),
        );
      case GuessPhase.playing:
      case GuessPhase.submitting:
      case GuessPhase.result:
        // Only reached without a round (built by the screens above).
        return const SizedBox.shrink();
    }
  }

  List<HintLine> _hintLines(AppLocalizations l, String lang, GuessState s) => [
    for (final hint in s.hints)
      HintLine(
        number: hint.position,
        title: lang == 'tr' ? hint.titleTr : hint.titleEn,
        body: lang == 'tr' ? hint.bodyTr : hint.bodyEn,
        semanticLabel: l.guessHintSemantic(
          hint.position,
          lang == 'tr' ? hint.titleTr : hint.titleEn,
          lang == 'tr' ? hint.bodyTr : hint.bodyEn,
        ),
      ),
  ];

  String _yearText(AppLocalizations l, int year) =>
      formatYear(year, bcLabel: l.eraBc, adLabel: l.eraAd);

  /// The answer's title without a trailing year that the card shows anyway
  /// (A12.3: "…tramvay, 1962 · 1962" → "…tramvay · 1962").
  String _answerTitle(String lang, RoundAnswer a) => stripAnswerYear(
    (lang == 'tr' ? a.resultTitleTr : a.resultTitleEn) ?? '',
    a.yearMin,
    a.yearMax,
  );

  String _answerYears(AppLocalizations l, RoundAnswer a) =>
      formatYearRange(a.yearMin, a.yearMax, bcLabel: l.eraBc, adLabel: l.eraAd);

  // ---- round result (A5.4) ------------------------------------------------

  /// Result map captions (A12.3). The small map (side card, phone) shows
  /// only "Tahminin" / "Gerçek": the distance is written next to the
  /// "Konum" title (phone: in the "Yer" bar label). The enlarged map adds the
  /// place names and the distance pill.
  WhereResult _whereResult(
    AppLocalizations l,
    String lang,
    GuessResult r, {
    required bool large,
  }) {
    final guess = r.guess;
    String caption(String base, String? place) => !large || place == null
        ? base
        : l.guessMapCaptionWithPlace(base, place);
    final km = guess == null || !large
        ? null
        : (r.score.distanceKm ?? haversineKm(guess.point, r.answer.point));
    return WhereResult(
      correct: r.answer.point,
      acceptanceRadiusKm: r.answer.acceptanceRadiusKm,
      guessLabel: guess == null
          ? null
          : caption(l.guessMapGuessCaption, _guessPlace),
      correctLabel: caption(l.guessMapActualCaption, _correctPlace),
      distanceLabel: km == null
          ? null
          : l.guessDistancePill(formatScore(km.round(), lang)),
    );
  }

  GuessMapConfig _resultMapConfig(
    AppLocalizations l,
    String lang,
    GuessState s,
    GuessResult r, {
    bool large = false,
    bool zoomButtons = true,
  }) {
    final result = _whereResult(l, lang, r, large: large);
    return buildWhereMapConfig(
      selected: r.guess?.point,
      result: result,
      regionId: s.meta?.regionId,
      languageCode: lang,
      onChanged: (_) {},
      // Room for the pin captions so they are never cut at the map's edge
      // or hidden under the zoom buttons / attribution.
      fitPadding: resultFitPadding(
        captions: [
          ?result.guessLabel,
          ?result.correctLabel,
          ?result.distanceLabel,
        ],
        // A12.3: the small desktop result map has no +/- column.
        controlsWidth: zoomButtons
            ? AppSizes.minTouchTarget + AppSpacing.s8
            : 0,
        attributionHeight: AppSizes.mapAttributionReserve,
      ),
      captionReserve: zoomButtons
          ? MapReservedAreas.result
          : MapReservedAreas.resultNoZoom,
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.error});

  final GameError error;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Semantics(
      liveRegion: true,
      child: Text(
        l.messageFor(error),
        key: const ValueKey('action-error'),
        style: AppTextStyles.caption.copyWith(color: AppColors.danger),
      ),
    );
  }
}

class _CenteredCard extends StatelessWidget {
  const _CenteredCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: AppCard(child: child),
      ),
    );
  }
}

class _FailedView extends StatelessWidget {
  const _FailedView({
    required this.message,
    required this.retryLabel,
    required this.onRetry,
  });

  final String message;
  final String retryLabel;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            message,
            key: const ValueKey('load-error'),
            style: AppTextStyles.body.copyWith(color: AppColors.danger),
          ),
        ),
        const SizedBox(height: AppSpacing.s16),
        AppButton(
          label: retryLabel,
          onPressed: onRetry,
          variant: AppButtonVariant.secondary,
        ),
      ],
    );
  }
}
