import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/game_error.dart';
import '../../core/api/models/guess_models.dart';
import '../../core/api/models/round_models.dart';
import '../../core/format/score_format.dart';
import '../../core/map/coordinate_format.dart';
import '../../core/map/geo_point.dart';
import '../../core/map/guess_map.dart';
import '../../core/map/map_overlay.dart';
import '../../core/layout/form_factor.dart';
import '../../core/map/nearest_place.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_sizes.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/theme/card_density.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/answer_caption.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/auth_header_action.dart';
import '../../core/widgets/app_icon_button.dart';
import '../../core/widgets/brand_logo.dart';
import '../../core/widgets/expanded_map_panel.dart';
import '../../core/widgets/image_kind_badge.dart';
import '../../core/widgets/info_pill.dart';
import '../../core/widgets/mobile_top_bar.dart';
import '../../core/widgets/round_progress_dots.dart';
import '../../core/widgets/round_result_cards.dart';
import '../../core/widgets/story_card.dart';
import '../../core/widgets/tour_help_button.dart';
import '../../core/widgets/where_card.dart';
import '../../core/widgets/where_map_box.dart';
import '../../core/widgets/year_slider_card.dart';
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
import 'guess_controller.dart';
import 'guess_layout.dart';
import 'guess_providers.dart';
import 'hints_block.dart';
import 'guess_state.dart';
import 'result_animation.dart';
import 'round_result_fallback.dart';
import 'mobile/mobile_guess_view.dart';
import 'mobile/mobile_hints_sheet.dart';
import 'mobile/mobile_result_view.dart';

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
    with SingleTickerProviderStateMixin {
  /// Place text of the current pin, reported by the map card (read by the
  /// enlarged map panel's Semantics value).
  String? _place;

  /// Room made for open hints (A5.5), sticky for the round: 0 = none, 1 = the
  /// year and map cards use the small (tiny) sizes, 2 = (windows that are
  /// already at the lowest level) also the step buttons and the pin info row
  /// are left out. Raised only when the hints list does not fit and lowered
  /// when the round changes or no hint is open. The photo and the page do
  /// not depend on it.
  int _squeeze = 0;
  String? _squeezeRound;

  /// Sizes derived from the window height (set in build).
  GuessLayout _layout = const GuessLayout.relaxed();

  // Enlarged map panel (A5.3c). The level survives rounds (kept in memory for
  // the whole game, nothing is persisted). One map instance: the GlobalKey
  // moves the same WhereMapBox between the card and the panel.
  bool _mapOpen = false;
  int _mapLevel = AppSizes.guessMapPanelDefaultLevel;
  final GlobalKey _mapKey = GlobalKey(debugLabel: 'where-map');
  final GuessMapController _mapController = GuessMapController();
  final FocusNode _expandFocus = FocusNode(debugLabel: 'expand-map');

  // Round result (A5.4): one animation drives the score count, the bars and
  // the map (line, answer pin, captions); place names for the two pin captions
  // are looked up on the map once the animation is done.
  late final ResultAnimation _resultAnim = ResultAnimation(this);
  final FocusNode _nextFocus = FocusNode(debugLabel: 'next-round');
  String? _guessPlace;
  String? _correctPlace;
  int _placeToken = 0;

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
      ..addStatusListener(_onResultStatus);
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeAutoOpenTour());
  }

  @override
  void dispose() {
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

  /// The result view appeared: start the animation (or show the end state at
  /// once with reduced motion) and move the focus to "Next round".
  void _onResultShown(GuessState next) {
    _placeToken++;
    setState(() {
      _guessPlace = null;
      _correctPlace = null;
    });
    if (next.result == null) {
      _resultAnim.finish();
    } else {
      _mapController.setResultProgress(line: 0, reveal: 0);
      _resultAnim.start(reduceMotion: MediaQuery.disableAnimationsOf(context));
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _nextFocus.requestFocus();
    });
  }

  void _onResultLeft() {
    _placeToken++;
    _resultAnim.finish();
    _mapController.setResultProgress(line: 1, reveal: 1);
    if (_guessPlace != null || _correctPlace != null) {
      setState(() {
        _guessPlace = null;
        _correctPlace = null;
      });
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
                  target: _mapKey,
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

  /// The enlarged map can be open while guessing and in the round result.
  bool _mapPhase(GuessState s) =>
      s.phase == GuessPhase.playing || s.phase == GuessPhase.result;

  bool _isWide(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= AppSizes.guessStackBreakpoint;

  void _setMapLevel(int level) => setState(() => _mapLevel = level);

  void _openMap() => setState(() => _mapOpen = true);

  /// The player closes the panel: focus returns to "Enlarge map".
  void _closeMap() {
    if (!_mapOpen) return;
    setState(() => _mapOpen = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _expandFocus.requestFocus();
    });
  }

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
        setState(() => _mapOpen = false); // the level stays remembered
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
    if (form.isMobile &&
        s.round != null &&
        (s.phase == GuessPhase.playing ||
            s.phase == GuessPhase.submitting ||
            s.phase == GuessPhase.result)) {
      return _withTour(l, _mobileScaffold(context, l, lang, s, form));
    }

    // Same side padding as AppHeader on a phone-width screen.
    final sidePadding =
        AppSizes.screenSizeForWidth(MediaQuery.sizeOf(context).width) ==
            ScreenSize.compact
        ? AppSizes.pagePaddingMobile
        : AppSizes.pagePaddingDesktop;

    // Density level of the wide layout, by window height and phase.
    final wide = _isWide(context);
    final layoutPhase = s.phase == GuessPhase.result
        ? GuessLayoutPhase.result
        : GuessLayoutPhase.guessing;
    final density = !wide
        ? CardDensity.normal
        : (widget.debugDensity ??
              GuessLayout.levelFor(
                MediaQuery.sizeOf(context).height,
                layoutPhase,
              ));

    return _withTour(
      l,
      Scaffold(
        backgroundColor: AppColors.background,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(l, lang, s, dense: wide && density.isTight),
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  LayoutBuilder(
                    builder: (context, viewport) {
                      _layout = GuessLayout.forWindow(
                        windowHeight: MediaQuery.sizeOf(context).height,
                        bodyHeight: viewport.maxHeight,
                        wide: wide,
                        phase: layoutPhase,
                        hasHints: false,
                        force: density,
                      );
                      return SingleChildScrollView(
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              maxWidth: AppSizes.maxContentWidth,
                            ),
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(
                                sidePadding,
                                _layout.topPadding,
                                sidePadding,
                                _layout.bottomPadding,
                              ),
                              child: _body(context, l, lang, s),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---- header -------------------------------------------------------------

  Widget _header(
    AppLocalizations l,
    String lang,
    GuessState s, {
    bool dense = false,
  }) {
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

    final round = s.round;
    final game = s.game;
    final remaining = s.remaining;
    final inResult = s.phase == GuessPhase.result;
    final gain = inResult ? (s.result?.score.roundScore ?? 0) : 0;
    return AppHeader(
      dense: dense,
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
        if (round != null && game != null) ...[
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (inResult)
                InfoPill(
                  label: '',
                  value: l.guessRoundCompleted(
                    round.roundNumber,
                    game.roundCount,
                  ),
                )
              else
                InfoPill(
                  label: l.guessRoundLabel,
                  value: l.guessRoundValue(round.roundNumber, game.roundCount),
                ),
              const SizedBox(width: AppSpacing.s8),
              RoundProgressDots(
                total: game.roundCount,
                current: round.roundNumber,
                semanticLabel: l.guessRoundProgressSemantic,
              ),
            ],
          ),
          // Score pill; in the result it also shows this round's gain
          // (hidden when the round gave 0 points).
          InfoPill(
            label: l.guessScoreLabel,
            value: formatScore(game.totalScore, lang),
            delta: gain > 0 ? l.guessScoreGain(formatScore(gain, lang)) : null,
            semanticLabel: gain > 0
                ? '${l.guessScoreLabel} ${formatScore(game.totalScore, lang)}. '
                      '${l.guessScoreGainSemantic(formatScore(gain, lang))}'
                : null,
          ),
          if (remaining != null &&
              (s.phase == GuessPhase.playing ||
                  s.phase == GuessPhase.submitting))
            InfoPill(
              label: '',
              value: _clockText(remaining),
              icon: LucideIcons.clock,
              highlighted: true,
              semanticLabel: l.guessTimeSemantic(
                _seconds(remaining) ~/ 60,
                _seconds(remaining) % 60,
              ),
            ),
        ],
        ?_helpButton(l, s, compact: true),
        // Sign-in only on the game-over page (never while playing).
        if (s.phase == GuessPhase.finished) const AuthHeaderAction(),
      ],
    );
  }

  static int _seconds(Duration d) => (d.inMilliseconds + 999) ~/ 1000;

  static String _clockText(Duration d) {
    final total = _seconds(d);
    final mm = (total ~/ 60).toString().padLeft(2, '0');
    final ss = (total % 60).toString().padLeft(2, '0');
    return '$mm:$ss';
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
        return _game(context, l, lang, s);
    }
  }

  Widget _game(
    BuildContext context,
    AppLocalizations l,
    String lang,
    GuessState s,
  ) {
    final round = s.round!;
    final right = _rightColumn(context, l, lang, s);
    return LayoutBuilder(
      builder: (context, constraints) {
        _sizeForOpenHints(
          context,
          l,
          lang,
          s,
          constraints.maxWidth - AppSizes.guessSidebarWidth - AppSpacing.s24,
        );
        final left = _leftColumn(l, lang, s, round);
        // Photo + sidebar stay together (gap 24) and are centred as a block.
        return Row(
          key: const ValueKey('guess-columns'),
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: _layout.photoWidth(
                constraints.maxWidth -
                    AppSizes.guessSidebarWidth -
                    AppSpacing.s24,
              ),
              child: left,
            ),
            const SizedBox(width: AppSpacing.s24),
            SizedBox(width: AppSizes.guessSidebarWidth, child: right),
          ],
        );
      },
    );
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

  // Memo of the last result-hints sizing (it scans many widths; the screen
  // rebuilds on every animation frame).
  Object? _hintSizingKey;
  GuessLayout? _hintSizing;
  bool _hintSizingStoryInCaption = false;

  /// A11.2: the story card does not fit under the photo without a page
  /// scroll (low windows): the story opens from a button in the answer
  /// caption instead (same dialog).
  bool _storyInCaption = false;

  /// Round result only: the hints card under the photo belongs to the left
  /// column's height, it is exactly as wide as the photo (3, 2 or 1 column by
  /// that width) and the photo shrinks to give it room. The two depend on each
  /// other, so the widest photo width whose 3:2 height still leaves room for
  /// the card at that width is searched (from the full width down in 6 px
  /// steps, never below 320 px). While guessing, the revealed hints are NOT
  /// here: they are listed in the right column (A5.5) and never change the
  /// photo.
  List<ResultHint> _resultHintItems(String lang, GuessState s) => [
    for (final hint in s.resultHints)
      ResultHint(
        title: lang == 'tr' ? hint.titleTr : hint.titleEn,
        body: lang == 'tr' ? hint.bodyTr : hint.bodyEn,
      ),
  ];

  void _sizeForOpenHints(
    BuildContext context,
    AppLocalizations l,
    String lang,
    GuessState s,
    double availableWidth,
  ) {
    final story = s.result?.story;
    _storyInCaption = false;
    if (s.phase != GuessPhase.result ||
        s.result == null ||
        (s.resultHints.isEmpty && story == null) ||
        _layout.photoMaxHeight.isInfinite) {
      return;
    }
    final storyText = story?.textFor(lang);
    final hasSource = story?.sourceUri != null;
    final base = _layout;
    final key = Object.hash(
      base.photoMaxHeight,
      base.density,
      availableWidth,
      lang,
      Object.hashAll([for (final h in s.resultHints) h.position]),
      storyText,
      hasSource,
    );
    if (_hintSizingKey == key && _hintSizing != null) {
      _layout = _hintSizing!;
      _storyInCaption = _hintSizingStoryInCaption;
      return;
    }

    final room = base.photoMaxHeight;
    final lead = base.density.isTight ? AppSpacing.s12 : AppSpacing.s16;
    const minWidth = 320.0;
    final resultHints = _resultHintItems(lang, s);

    // Hints card and (A11.2) story card under the photo, each with its gap.
    double blockAt(double width, {required bool withStory}) =>
        (resultHints.isEmpty
            ? 0
            : ResultHintsCard.measureHeight(
                    context,
                    title: l.guessResultHintsTitle,
                    hints: resultHints,
                    width: width,
                    density: base.density,
                  ) +
                  lead) +
        (storyText == null || !withStory
            ? 0
            : StoryCard.measureHeight(
                    context,
                    labels: l.storyLabels,
                    text: storyText,
                    hasSource: hasSource,
                    width: width,
                    density: base.density,
                  ) +
                  lead);

    ({double width, double block}) search({required bool withStory}) {
      var width = availableWidth < minWidth ? minWidth : availableWidth;
      var block = blockAt(width, withStory: withStory);
      while (width > minWidth) {
        // fits when the photo's 3:2 height is within what the cards leave
        if (width / 1.5 <= room - block) break;
        width = width - 6 < minWidth ? minWidth : width - 6;
        block = blockAt(width, withStory: withStory);
      }
      return (width: width, block: block);
    }

    var found = search(withStory: storyText != null);
    // The card must not push the page into a scroll, nor squeeze the photo
    // below AppSizes.storyCardMinPhotoWidth (or below the width the window
    // offers, when that is already smaller): otherwise the caption button
    // takes its place and the photo is sized for the hints alone.
    final minPhoto = availableWidth < AppSizes.storyCardMinPhotoWidth
        ? availableWidth
        : AppSizes.storyCardMinPhotoWidth;
    if (storyText != null &&
        (found.width / 1.5 > room - found.block + 0.5 ||
            found.width < minPhoto - 0.5)) {
      _storyInCaption = true;
      found = search(withStory: false);
    }
    final width = found.width;
    final block = found.block;
    _layout = base.withPhotoHeight(
      width / 1.5 < room - block ? width / 1.5 : room - block,
    );
    _hintSizingKey = key;
    _hintSizing = _layout;
    _hintSizingStoryInCaption = _storyInCaption;
  }

  /// The hints list does not fit its area: give it room by shrinking the year
  /// and map cards; on the lowest windows also drop the step buttons and the
  /// pin info row. Long texts / low windows still scroll inside the list.
  void _makeRoomForHints() {
    if (!mounted) return;
    final target = _layout.density.isTiny ? 2 : 1;
    if (_squeeze < target) setState(() => _squeeze = target);
  }

  Widget _leftColumn(
    AppLocalizations l,
    String lang,
    GuessState s,
    RoundView round,
  ) {
    final urls = ref.watch(imageUrlBuilderProvider);
    final real = round.image.kind != 'ai';
    // Round result: the answer sits on the photo and the hints are listed
    // as a card underneath (no tip text).
    final result = s.phase == GuessPhase.result ? s.result : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            final wideOpen = _mapOpen && _mapPhase(s) && _isWide(context);
            final fraction = AppSizes.guessMapPanelFractions[_mapLevel];
            // PhotoFrame is 3:2; the panel is a fraction of the photo area.
            final photoHeight = box.maxWidth / (3 / 2);
            return Stack(
              clipBehavior: Clip.none,
              children: [
                KeyedSubtree(
                  key: _tourPhotoKey,
                  child: ZoomablePhoto(
                    key: ValueKey('photo-${round.roundId}'),
                    image: ref.watch(guessImageProviderProvider)(
                      round.image.urlFor(urls),
                    ),
                    labels: l.zoomablePhotoLabels,
                    semanticLabel: _layout.density.isTight && result == null
                        ? '${l.guessPhotoSemantic}. ${l.guessPhotoTip}'
                        : l.guessPhotoSemantic,
                    controlsAtLeft: wideOpen && result == null,
                    controlsAtTop: result != null,
                    caption: result == null
                        ? null
                        : _answerCaption(l, lang, result),
                    topLeft: ImageKindBadge(
                      kind: real ? ImageKind.real : ImageKind.ai,
                      label: real ? l.guessKindReal : l.guessKindAi,
                    ),
                  ),
                ),
                if (wideOpen)
                  Positioned(
                    right: AppSizes.guessMapPanelInset,
                    bottom: AppSizes.guessMapPanelInset,
                    child: _mapPanel(
                      l,
                      lang,
                      s,
                      size: Size(
                        box.maxWidth * fraction,
                        photoHeight * fraction,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        if (result != null) ...[
          if (s.resultHints.isNotEmpty) ...[
            SizedBox(
              height: _layout.density.isTight ? AppSpacing.s12 : AppSpacing.s16,
            ),
            ResultHintsCard(
              density: _layout.density,
              title: l.guessResultHintsTitle,
              hints: _resultHintItems(lang, s),
            ),
          ],
          if (result.story != null && !_storyInCaption) ...[
            SizedBox(
              height: _layout.density.isTight ? AppSpacing.s12 : AppSpacing.s16,
            ),
            StoryCard(
              density: _layout.density,
              labels: l.storyLabels,
              text: result.story!.textFor(lang),
              onOpenSource: storySourceOpener(ref, result.story),
            ),
          ],
        ] else ...[
          // The tip goes on tight windows (it stays in the photo's Semantics).
          if (!_layout.density.isTight) ...[
            const SizedBox(height: AppSpacing.s12),
            Text(
              l.guessPhotoTip,
              style: AppTextStyles.labelSmall.copyWith(
                fontWeight: FontWeight.w500,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ],
      ],
    );
  }

  Widget _answerCaption(AppLocalizations l, String lang, GuessResult result) {
    final a = result.answer;
    final title = (lang == 'tr' ? a.resultTitleTr : a.resultTitleEn) ?? '';
    final credit = [
      if (a.author != null && a.author!.trim().isNotEmpty) a.author!.trim(),
      if (a.license != null && a.license!.trim().isNotEmpty) a.license!.trim(),
    ].join(' · ');
    final story = result.story;
    return AnswerCaption(
      eyebrow: l.guessCorrectAnswer,
      title: title,
      yearText: _answerYears(l, a),
      sourceLine: credit.isEmpty ? null : l.guessSourceCredit(credit),
      trailing: story == null || !_storyInCaption
          ? null
          : AppButton(
              key: const ValueKey('story-caption-button'),
              label: l.resultStoryTitle,
              size: AppButtonSize.small,
              // Filled: it sits on the dark photo fade (A12.1).
              variant: AppButtonVariant.tonal,
              leadingIcon: LucideIcons.bookOpen,
              onPressed: () => showStoryDialog(
                context,
                labels: l.storyLabels,
                text: story.textFor(lang),
                onOpenSource: storySourceOpener(ref, story),
              ),
            ),
    );
  }

  String _yearText(AppLocalizations l, int year) =>
      formatYear(year, bcLabel: l.eraBc, adLabel: l.eraAd);

  String _answerYears(AppLocalizations l, RoundAnswer a) =>
      a.yearMin == a.yearMax
      ? _yearText(l, a.yearMin)
      : '${_yearText(l, a.yearMin)} – ${_yearText(l, a.yearMax)}';

  Widget _rightColumn(
    BuildContext context,
    AppLocalizations l,
    String lang,
    GuessState s,
  ) {
    if (s.phase == GuessPhase.result) return _resultColumn(l, lang, s);

    final clock = ref.read(clockProvider);
    final submitting = s.phase == GuessPhase.submitting;

    final d = _layout.density;
    if (_squeezeRound != s.round?.roundId || s.hints.isEmpty) {
      _squeezeRound = s.round?.roundId;
      _squeeze = 0;
    }
    final squeezed = _squeeze >= 1 && !d.isTiny;
    final cardDensity = squeezed ? CardDensity.tiny : d;
    final ultra = _squeeze >= 2 && d.isTiny;
    final gap = SizedBox(height: cardDensity.sectionGap);
    final buttonSize = cardDensity.isTiny
        ? AppButtonSize.medium
        : AppButtonSize.large;
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KeyedSubtree(
          key: _tourYearKey,
          child: YearSliderCard(
            year: s.year,
            maxYear: clock().year,
            onChanged: _controller.setYear,
            labels: l.yearSliderLabels,
            density: cardDensity,
            showSteps: !ultra,
          ),
        ),
        gap,
        WhereCard(
          selected: s.pin,
          onChanged: _controller.setPin,
          labels: l.whereLabels,
          languageCode: lang,
          mapBuilder: ref.watch(guessMapBuilderProvider),
          density: cardDensity,
          showInfo: !ultra,
          regionId: s.meta?.regionId,
          controller: _mapController,
          mapKey: _mapKey,
          mapExpanded: _mapOpen && s.phase == GuessPhase.playing,
          expandFocusNode: _expandFocus,
          onExpand: s.phase == GuessPhase.playing ? _openMap : null,
          onPlaceChanged: (text) {
            if (mounted && text != _place) setState(() => _place = text);
          },
        ),
        gap,
        Row(
          children: [
            if (s.showHintButton) ...[
              AppButton(
                label: l.guessHintButton,
                suffixLabel: l.guessHintCost,
                variant: AppButtonVariant.ghost,
                size: buttonSize,
                leadingIcon: LucideIcons.lightbulb,
                leadingIconColor: AppColors.accentText,
                onPressed: s.canRevealHint ? _controller.revealHint : null,
              ),
              const SizedBox(width: AppSpacing.s10),
            ],
            Expanded(
              child: KeyedSubtree(
                key: _tourSubmitKey,
                child: AppButton(
                  label: submitting ? l.guessSubmitting : l.guessSubmit,
                  size: buttonSize,
                  fullWidth: true,
                  trailingIcon: LucideIcons.arrowRight,
                  onPressed: s.canSubmit ? () => _controller.submit() : null,
                ),
              ),
            ),
          ],
        ),
        if (s.actionError != null) ...[
          const SizedBox(height: AppSpacing.s12),
          _InlineError(error: s.actionError!),
        ],
        // Revealed hints (A5.5): under the buttons, in the height that is
        // left, scrolling inside itself.
        if (s.hints.isNotEmpty) ...[
          gap,
          Expanded(
            child: GuessHintsList(
              hints: _hintLines(l, lang, s),
              semanticTitle: l.guessHintsTitle,
              onOverflow: _makeRoomForHints,
            ),
          ),
        ] else
          const Spacer(),
      ],
    );
    return SizedBox(
      height: _layout.guessingColumnHeight(
        hasError: s.actionError != null,
        hasHints: s.hints.isNotEmpty,
      ),
      child: column,
    );
  }

  // ---- round result (A5.4) ------------------------------------------------

  WhereResult _whereResult(AppLocalizations l, String lang, GuessResult r) {
    final guess = r.guess;
    String caption(String base, String? place) =>
        place == null ? base : l.guessMapCaptionWithPlace(base, place);
    final km = guess == null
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
    GuessResult r,
  ) => buildWhereMapConfig(
    selected: r.guess?.point,
    result: _whereResult(l, lang, r),
    regionId: s.meta?.regionId,
    languageCode: lang,
    onChanged: (_) {},
  );

  Widget _resultColumn(AppLocalizations l, String lang, GuessState s) {
    final r = s.result;
    final error = s.actionError == null ? null : l.messageFor(s.actionError!);
    if (r == null) {
      return RoundResultFallback(
        isLastRound: s.isLastRound,
        onNext: _controller.nextRound,
        nextFocusNode: _nextFocus,
        errorText: error,
      );
    }

    final sc = r.score;
    final a = r.answer;
    final guess = r.guess;
    final wl = l.whereLabels;

    final verdict = YearVerdict.compute(
      guessYear: guess?.year,
      answerMin: a.yearMin,
      answerMax: a.yearMax,
    );
    final verdictText = switch (verdict.kind) {
      YearVerdictKind.exact => l.guessExactHit,
      YearVerdictKind.inRange => l.guessInRange,
      YearVerdictKind.off => l.guessYearsOff(verdict.years),
      YearVerdictKind.none => l.guessNoGuess,
    };
    // Short windows drop the explanations (they stay in the Semantics label).
    final d = _layout.density;
    final fullYearSummary = verdict.recentPeriod
        ? '$verdictText ${l.guessRecentTolerance}'
        : verdictText;
    final yearSummary = d.hidesHints ? verdictText : fullYearSummary;
    final layout = TimelineLayout.compute(
      guessYear: guess?.year,
      answerMin: a.yearMin,
      answerMax: a.yearMax,
    );

    final km = guess == null
        ? null
        : (sc.distanceKm ?? haversineKm(guess.point, a.point));
    final kmText = km == null ? null : formatScore(km.round(), lang);
    final summaryText = kmText == null
        ? l.guessNoGuess
        : l.guessDistanceAway(kmText);

    final penalty = sc.hintPenalty;
    final semantic = kmText == null
        ? l.guessResultSemanticNoGuess(
            formatScore(sc.roundScore, lang),
            formatScore(sc.yearScore, lang),
            formatScore(sc.locationScore, lang),
          )
        : l.guessResultSemanticFull(
            formatScore(sc.roundScore, lang),
            formatScore(sc.yearScore, lang),
            formatScore(sc.locationScore, lang),
            kmText,
            fullYearSummary,
          );

    final panelOpen = _mapOpen && _mapPhase(s);
    final progress = _resultAnim.score;
    final gap = SizedBox(height: d.sectionGap);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          explicitChildNodes: true,
          label: semantic,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RoundScoreCard(
                title: l.guessResultThisRound,
                score: sc.roundScore,
                outOf: l.guessResultOutOf,
                languageCode: lang,
                penaltyText: penalty > 0
                    ? l.guessResultHintPenaltyLine(formatScore(penalty, lang))
                    : null,
                progress: progress,
                density: d,
              ),
              gap,
              TimeResultCard(
                title: l.guessResultTimeTitle,
                valueText: l.guessResultPartOf(formatScore(sc.yearScore, lang)),
                score: sc.yearScore,
                barSemanticLabel: l.guessResultTimeBarSemantic,
                layout: layout,
                timelineTexts: TimelineTexts(
                  guessCaption: l.guessTimelineGuess,
                  actualCaption: l.guessTimelineActual,
                  guessYear: guess == null ? null : _yearText(l, guess.year),
                  actualYear: _answerYears(l, a),
                  axisStart: _yearText(l, layout.axisMin),
                  axisEnd: _yearText(l, layout.axisMax),
                ),
                summary: yearSummary,
                progress: progress,
                density: d,
              ),
              gap,
              LocationResultCard(
                title: l.guessResultPlaceTitle,
                valueText: l.guessResultPartOf(
                  formatScore(sc.locationScore, lang),
                ),
                score: sc.locationScore,
                barSemanticLabel: l.guessResultPlaceBarSemantic,
                config: _resultMapConfig(l, lang, s, r),
                mapBuilder: ref.watch(guessMapBuilderProvider),
                controller: _mapController,
                mapKey: _mapKey,
                mapSemanticLabel: l.guessResultMapSemantic,
                mapSemanticValue: summaryText,
                mapSemanticHint: wl.mapSemanticHint,
                zoomInLabel: wl.zoomIn,
                zoomOutLabel: wl.zoomOut,
                summary: d.hidesHints ? null : summaryText,
                density: d,
                mapExpanded: panelOpen,
                expandedPlaceholder: wl.expandedPlaceholder ?? '',
                expandButton: wl.expand == null
                    ? null
                    : AppIconButton(
                        icon: LucideIcons.maximize2,
                        semanticLabel: wl.expand!,
                        size: AppIconButtonSize.small36,
                        focusNode: _expandFocus,
                        onPressed: _openMap,
                      ),
                progress: progress,
              ),
            ],
          ),
        ),
        gap,
        if (error != null) ...[
          Text(
            error,
            key: const ValueKey('action-error'),
            style: AppTextStyles.caption.copyWith(color: AppColors.danger),
          ),
          const SizedBox(height: AppSpacing.s12),
        ],
        AppButton(
          label: s.isLastRound ? l.guessSeeResults : l.guessNextRound,
          onPressed: _controller.nextRound,
          focusNode: _nextFocus,
          size: d.isTiny ? AppButtonSize.medium : AppButtonSize.large,
          fullWidth: true,
          trailingIcon: LucideIcons.arrowRight,
        ),
      ],
    );
  }
}

extension on _GuessScreenState {
  /// The enlarged panel: the same [WhereMapBox] (same GlobalKey) the card
  /// shows while closed.
  Widget _mapPanel(
    AppLocalizations l,
    String lang,
    GuessState s, {
    Size? size,
  }) {
    final wl = l.whereLabels;
    final pin = s.pin;
    final result = s.phase == GuessPhase.result ? s.result : null;
    final String value;
    if (result != null) {
      final km = result.guess == null
          ? null
          : (result.score.distanceKm ??
                haversineKm(result.guess!.point, result.answer.point));
      value = km == null
          ? l.guessNoGuess
          : l.guessDistanceAway(formatScore(km.round(), lang));
    } else if (pin == null) {
      value = wl.noPin;
    } else {
      final coords = formatCoordinate(pin, wl.coordinates);
      value = _place == null ? coords : '$_place, $coords';
    }
    final last = AppSizes.guessMapPanelFractions.length - 1;
    return ExpandedMapPanel(
      labels: l.expandedMapPanelLabels,
      size: size,
      onClose: _closeMap,
      onLarger: _mapLevel < last ? () => _setMapLevel(_mapLevel + 1) : null,
      onSmaller: _mapLevel > 0 ? () => _setMapLevel(_mapLevel - 1) : null,
      child: WhereMapBox(
        key: _mapKey,
        config: result != null
            ? _resultMapConfig(l, lang, s, result)
            : buildWhereMapConfig(
                selected: s.pin,
                result: null,
                regionId: s.meta?.regionId,
                languageCode: lang,
                onChanged: _controller.setPin,
              ),
        mapBuilder: ref.watch(guessMapBuilderProvider),
        controller: _mapController,
        semanticLabel: result != null
            ? l.guessResultMapSemantic
            : wl.mapSemanticLabel,
        semanticValue: value,
        semanticHint: wl.mapSemanticHint,
        zoomInLabel: wl.zoomIn,
        zoomOutLabel: wl.zoomOut,
        interactive: result == null,
        onDropAtCenter: _controller.setPin,
        focusRingInside: true,
        borderRadius: AppRadius.card,
      ),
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
