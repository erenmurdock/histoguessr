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
import '../../core/widgets/film_frame.dart';
import '../../core/widgets/guess_side_panel.dart';
import '../../core/map/map_fit.dart';
import '../../core/widgets/photo_overlay_box.dart';
import '../../core/widgets/photo_stage.dart';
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
    with SingleTickerProviderStateMixin {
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
        controlsWidth: AppSizes.minTouchTarget + AppSpacing.s8,
        attributionHeight: AppSizes.mapAttributionReserve,
      ),
      captionReserve: MapReservedAreas.result,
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
