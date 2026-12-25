part of '../guess_screen.dart';

/// Mobile play screens of [GuessScreen] (A9.1a, designs 9 and 10). They share
/// everything with the desktop screen (controller, clock, result animation,
/// the single map instance and its camera logic); only the layout differs.
extension _MobileGuess on _GuessScreenState {
  Widget _mobileScaffold(
    BuildContext context,
    AppLocalizations l,
    String lang,
    GuessState s,
    GuessFormFactor form,
  ) {
    final landscape = form == GuessFormFactor.mobileLandscape;
    final Widget body;
    if (s.phase == GuessPhase.result) {
      body = s.result == null
          ? _mobileTimedOut(context, l, lang, s, landscape)
          : _mobileResult(context, l, lang, s, landscape);
    } else {
      body = _mobileGuessing(context, l, lang, s, landscape);
    }
    final guessing = s.phase != GuessPhase.result;
    return Scaffold(
      // A12.2: the guess screen's body is the navy dock; the result sits on
      // the page background.
      backgroundColor: guessing ? AppColors.dock : AppColors.background,
      // There is no text input on these screens: the page never resizes.
      resizeToAvoidBottomInset: false,
      // A tap anywhere skips a running result sequence (A12.3).
      body: Listener(onPointerDown: (_) => _skipResult(), child: body),
    );
  }

  /// Top row of the phone guess screen (A12.2).
  Widget _phoneTopBar(
    AppLocalizations l,
    String lang,
    GuessState s, {
    bool inResult = false,
  }) {
    final round = s.round!;
    final game = s.game;
    final total = game?.roundCount ?? 5;
    final remaining = inResult ? null : s.remaining;
    final score = formatScore(_shownTotal(s), lang);
    final bar = PhoneTopBar(
      timeUrgent: _urgent(remaining),
      animateScore: !_resultAnim.instant,
      round: round.roundNumber,
      roundCount: total,
      roundsSemantic: l.guessRoundBoxesSemantic(round.roundNumber, total),
      scoreText: score,
      scoreSemantic: l.guessScoreSemantic(score),
      timeText: remaining == null
          ? null
          : _GuessScreenState._minuteText(remaining),
      timeSemantic: remaining == null
          ? null
          : l.guessTimeSemantic(
              _GuessScreenState._seconds(remaining) ~/ 60,
              _GuessScreenState._seconds(remaining) % 60,
            ),
    );
    if (!inResult) return bar;
    // "+945" under the total (A12.3).
    return Stack(
      clipBehavior: Clip.none,
      children: [
        bar,
        if (_gainShown)
          Positioned(
            right: AppSizes.phoneSideInset,
            bottom: -AppSpacing.s12,
            child: ScoreGainBadge(text: _gainText(lang, s), onDone: _hideGain),
          ),
      ],
    );
  }

  /// The photo slot of the phone (A12.3): on "Next round" the photo slides
  /// out to the left and the next one (dark until its round is there) comes
  /// in from the right; no holes on the phone.
  Widget _phonePhotoSlot(
    AppLocalizations l,
    String lang,
    GuessState s,
    Widget current,
  ) {
    final from = _slideFrom;
    final round = s.round!;
    final List<FilmSlideFrame> frames;
    if (from == null) {
      frames = [
        FilmSlideFrame(
          key: ValueKey('phone-frame-${round.roundId}'),
          role: FilmSlideRole.resting,
          child: current,
        ),
      ];
    } else {
      final arrived = from.round?.roundId != round.roundId;
      frames = [
        FilmSlideFrame(
          key: ValueKey('phone-frame-${from.round!.roundId}'),
          role: FilmSlideRole.outgoing,
          child: arrived
              ? _mobilePhoto(l, lang, from, result: from.result, tour: false)
              : current,
        ),
        FilmSlideFrame(
          key: ValueKey(
            arrived ? 'phone-frame-${round.roundId}' : 'phone-frame-dark',
          ),
          role: FilmSlideRole.incoming,
          child: arrived
              ? current
              : const ColoredBox(
                  key: ValueKey('dark-frame'),
                  color: AppColors.film,
                  child: FilmWaitSweep(),
                ),
        ),
      ];
    }
    return ClipRect(
      // Clipped only while frames slide (no clip layer at rest).
      clipBehavior: _slideFrom == null ? Clip.none : Clip.hardEdge,
      child: FilmSlide(progress: _slideCurve, frames: frames),
    );
  }

  Widget _mobilePhoto(
    AppLocalizations l,
    String lang,
    GuessState s, {
    GuessResult? result,
    bool tour = true,
  }) {
    final round = s.round!;
    final real = round.image.kind != 'ai';
    final imageFor = ref.watch(guessImageProviderProvider);
    final urls = ref.watch(imageUrlBuilderProvider);
    final image = imageFor(round.image.urlFor(urls));
    // Thumb and full of this round together; the thumb shows first.
    final preview = imageFor(
      round.image.urlFor(urls, variant: ImageVariant.thumb),
    );
    return KeyedSubtree(
      key: tour ? _tourPhotoKey : null,
      child: DevelopingPhoto(
        image: image,
        preview: preview,
        builder: (context, shown) => PhonePhoto(
          key: ValueKey('photo-${round.roundId}'),
          image: shown,
          imageSize: round.image.width > 0 && round.image.height > 0
              ? Size(
                  round.image.width.toDouble(),
                  round.image.height.toDouble(),
                )
              : null,
          labels: PhotoStageLabels(
            photo: l.zoomablePhotoLabels,
            fitAll: l.guessFitAll,
            fill: l.guessFitFill,
          ),
          fullscreenAtTop: s.phase == GuessPhase.result,
          semanticLabel: '${l.guessPhotoSemantic}. ${l.guessPhotoTip}',
          topLeft: ImageKindBadge(
            kind: real ? ImageKind.real : ImageKind.ai,
            label: real ? l.guessKindReal : l.guessKindAi,
          ),
          topRight: result == null && tour
              ? _helpButton(l, s, overPhoto: true)
              : null,
        ),
      ),
    );
  }

  String _mobilePinValue(AppLocalizations l, GuessState s) {
    final pin = s.pin;
    return pin == null
        ? l.guessMobileTabWherePlaceholder
        : formatCoordinate(pin, l.whereLabels.coordinates);
  }

  /// The one map widget (same GlobalKey as on the desktop screen).
  Widget _mobileMapBox(
    AppLocalizations l,
    String lang,
    GuessState s, {
    GuessResult? result,
    GuessMapConfig? resultConfig,
    bool expanded = false,
  }) {
    final wl = l.whereLabels;
    final String value;
    if (result != null) {
      final km = result.guess == null
          ? null
          : (result.score.distanceKm ??
                haversineKm(result.guess!.point, result.answer.point));
      value = km == null
          ? l.guessNoGuess
          : l.guessDistanceAway(formatScore(km.round(), lang));
    } else if (s.pin == null) {
      value = wl.noPin;
    } else {
      value = formatCoordinate(s.pin!, wl.coordinates);
    }
    return WhereMapBox(
      key: _phoneMapKey(s.round!.roundId),
      config: result != null
          ? resultConfig!
          : buildWhereMapConfig(
              selected: s.pin,
              result: null,
              regionId: s.meta?.regionId,
              languageCode: lang,
              onChanged: _controller.setPin,
              attributionTop: true,
              attributionRightInset: expanded
                  ? AppSizes.mapAttributionTopInset
                  : 0,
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
      loadLabels: wl.mapLoad,
      interactive: result == null,
      onDropAtCenter: _controller.setPin,
      focusRingInside: true,
      borderRadius: expanded ? 0 : AppRadius.flap,
      // +/- only on the full-screen map (A12.4b); fingers zoom the small one.
      showZoomButtons: expanded,
      zoomButtonSize: AppIconButtonSize.medium44,
    );
  }

  Widget _mobileGuessing(
    BuildContext context,
    AppLocalizations l,
    String lang,
    GuessState s,
    bool landscape,
  ) {
    final round = s.round!;
    final submitting = s.phase == GuessPhase.submitting;
    final pin = s.pin;
    final wl = l.whereLabels;
    return ValueListenableBuilder<int?>(
      valueListenable: _spinYear,
      builder: (context, spin, _) => MobileGuessView(
        key: ValueKey('mobile-guess-${round.roundId}'),
        landscape: landscape,
        entering: _enteredRound == round.roundId,
        fastYearFlaps: spin != null,
        topBar: _phoneTopBar(l, lang, s),
        photo: _phonePhotoSlot(l, lang, s, _mobilePhoto(l, lang, s)),
        mapBox: _mobileMapBox(l, lang, s, expanded: _phoneMapOpen),
        mapExpanded: _phoneMapOpen,
        openMapLabel: l.guessMobileMapExpand,
        closeMapLabel: l.guessMapShrink,
        onOpenMap: _openPhoneMap,
        onCloseMap: _closePhoneMap,
        openMapFocus: _expandFocus,
        year: spin ?? s.year,
        maxYear: ref.read(clockProvider)().year,
        onYearChanged: (y) {
          _stopSpin();
          _controller.setYear(y);
        },
        yearLabels: l.yearSliderLabels,
        yearFlapSemantic: l.guessYearFlapSemantic,
        yearTabLabel: l.guessMobileTabWhen,
        yearTabValue: _yearText(l, s.year),
        placeTabLabel: l.guessMobileTabWhere,
        placeTabValue: _mobilePinValue(l, s),
        tabsSemantic: l.guessMobileTabsSemantic,
        placeText: pin == null
            ? l.guessMapHintTap
            : (_place ?? formatCoordinate(pin, wl.coordinates)),
        submitLabel: submitting ? l.guessSubmitting : l.guessSubmit,
        onSubmit: s.canSubmit ? () => _controller.submit() : null,
        hintsLabel: s.hints.isEmpty
            ? l.guessMobileHintsButton
            : l.guessMobileHintsButtonCount(s.hints.length),
        onHints: s.showHintButton && !submitting
            ? () => _openHintsSheet(context, readOnly: false)
            : null,
        hintCount: s.hints.length,
        actionError: s.actionError == null
            ? null
            : l.messageFor(s.actionError!),
        tourYearKey: _tourYearKey,
        tourSubmitKey: _tourSubmitKey,
        tourPlaceTabKey: _tourPlaceTabKey,
      ),
    );
  }

  Widget _phoneAnswerCard(AppLocalizations l, String lang, GuessState s) {
    final r = s.result!;
    final a = r.answer;
    final title = _answerTitle(lang, a);
    final credit = [
      if (a.author != null && a.author!.trim().isNotEmpty) a.author!.trim(),
      if (a.license != null && a.license!.trim().isNotEmpty) a.license!.trim(),
    ].join(' · ');
    return AnswerCard(
      eyebrow: l.guessCorrectAnswer,
      place: title,
      years: _cardYears(l, lang, a),
      sourceLine: credit.isEmpty ? null : l.guessSourceCredit(credit),
      phone: true,
    );
  }

  /// What the phone's result map writes (A12.4b, design 07): "Tahminin ·
  /// Viyana", "Gerçek" and the distance; when these do not find a clean
  /// place on the small map only "Tahminin" / "Gerçek" stay and the distance
  /// goes to the "Yer" bar (`kmOnMap` false). The camera is the same for
  /// both, so the choice is made before the map is drawn.
  ({GuessMapConfig config, bool kmOnMap}) _phoneResultMap(
    AppLocalizations l,
    String lang,
    GuessState s,
    GuessResult r,
    Size map,
  ) {
    const reserved = MapReservedAreas.resultPhone;
    final guess = r.guess?.point;
    final answer = r.answer.point;
    final km = guess == null
        ? null
        : (r.score.distanceKm ?? haversineKm(guess, answer));
    final kmLabel = km == null
        ? null
        : l.guessMobileKm(formatScore(km.round(), lang));
    final padding = resultFitPadding(
      captions: [
        if (guess != null) l.guessMapGuessCaption,
        l.guessMapActualCaption,
        ?kmLabel,
      ],
      controlsWidth: 0,
      attributionHeight: AppSizes.mapAttributionReserve,
    );
    GuessMapConfig config(String? guessLabel, String? distance) =>
        buildWhereMapConfig(
          selected: guess,
          result: WhereResult(
            correct: answer,
            acceptanceRadiusKm: r.answer.acceptanceRadiusKm,
            guessLabel: guessLabel,
            correctLabel: l.guessMapActualCaption,
            distanceLabel: distance,
          ),
          regionId: s.meta?.regionId,
          languageCode: lang,
          onChanged: (_) {},
          fitPadding: padding,
          captionReserve: reserved,
        );
    if (guess == null || kmLabel == null) {
      return (config: config(null, null), kmOnMap: false);
    }
    final name = _pinName;
    final long = name == null
        ? l.guessMapGuessCaption
        : l.guessMapCaptionWithPlace(l.guessMapGuessCaption, name);
    final full = config(long, kmLabel);
    final overlay = full.overlay;
    final bounds = overlay.fitBounds;
    final path = overlay.linePath;
    var clean = false;
    if (bounds != null && path != null) {
      final camera = fitResultCamera(
        map: map,
        bounds: bounds,
        padding: padding,
        pins: [?overlay.guess, ?overlay.correct],
        reserved: reserved,
      );
      Offset at(GeoPoint p) => projectOnResultCamera(p, camera, map);
      clean = placeResultCaptions(
        map: map,
        guessPin: at(overlay.guess!),
        guessCaption: captionPillSize(long),
        correctPin: at(overlay.correct!),
        correctCaption: captionPillSize(l.guessMapActualCaption),
        distanceAt: at(lineMidpoint(path)),
        distanceCaption: captionPillSize(kmLabel),
        reserved: reserved.rectsIn(map),
      ).clean;
    }
    return clean
        ? (config: full, kmOnMap: true)
        : (config: config(l.guessMapGuessCaption, null), kmOnMap: false);
  }

  Widget _phoneMapCard(Widget map) => Container(
    key: const ValueKey('phone-result-map-card'),
    padding: const EdgeInsets.all(AppSizes.phoneMapCardPadding),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.card),
    ),
    child: map,
  );

  /// "Hikâye" (story dialog) or, without a story, "İpuçları" (hints sheet)
  /// beside "Sonraki tur"; the other one, when both exist, is in the sheet.
  Widget _phoneResultActions(
    BuildContext context,
    AppLocalizations l,
    String lang,
    GuessState s, {
    required bool landscape,
  }) {
    final story = s.result?.story;
    final hasHints = s.resultHints.isNotEmpty;
    String? asideLabel;
    String asideText = '';
    IconData asideIcon = LucideIcons.lightbulb;
    VoidCallback? onAside;
    if (story != null) {
      asideLabel = l.resultStoryTitle;
      asideText = l.resultStoryTitle;
      asideIcon = LucideIcons.bookOpen;
      onAside = () => showStoryDialog(
        context,
        labels: l.storyLabels,
        text: story.textFor(lang),
        onOpenSource: storySourceOpener(ref, story),
      );
    } else if (hasHints) {
      asideLabel = l.guessMobileHintsButton;
      onAside = () => _openHintsSheet(context, readOnly: true);
    }
    return PhoneActionRow(
      primaryLabel: s.isLastRound ? l.guessSeeResults : l.guessNextRound,
      onPrimary: s.advancing ? null : _onNextPressed,
      primaryFocusNode: _nextFocus,
      asideLabel: asideLabel,
      asideText: asideText,
      asideIcon: asideIcon,
      onAside: onAside,
      asideCount: story == null ? s.resultHints.length : 0,
      bottomPadding: landscape
          ? AppSizes.phoneActionTop
          : AppSizes.phoneActionBottom,
      topPadding: landscape ? AppSpacing.s8 : AppSizes.phoneActionTop,
      horizontalPadding: landscape ? AppSpacing.s12 : AppSizes.phoneResultInset,
    );
  }

  Widget? _phoneError(AppLocalizations l, GuessState s, double side) =>
      s.actionError == null
      ? null
      : Padding(
          padding: EdgeInsets.fromLTRB(side, AppSpacing.s8, side, 0),
          child: _InlineError(error: s.actionError!),
        );

  Widget _mobileResult(
    BuildContext context,
    AppLocalizations l,
    String lang,
    GuessState s,
    bool landscape,
  ) {
    final r = s.result!;
    final sc = r.score;
    final a = r.answer;
    final guess = r.guess;

    final verdict = YearVerdict.compute(
      guessYear: guess?.year,
      answerMin: a.yearMin,
      answerMax: a.yearMax,
    );
    final yearDetail = switch (verdict.kind) {
      YearVerdictKind.exact => l.guessMobileYearExact,
      YearVerdictKind.inRange => l.guessMobileYearInRange,
      YearVerdictKind.off => l.guessMobileYearsOff(verdict.years),
      YearVerdictKind.none => l.guessNoGuess,
    };
    final km = guess == null
        ? null
        : (sc.distanceKm ?? haversineKm(guess.point, a.point));
    final kmText = km == null ? null : formatScore(km.round(), lang);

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
            verdict.kind == YearVerdictKind.off
                ? l.guessYearsOff(verdict.years)
                : yearDetail,
          );

    final side = landscape ? AppSpacing.s12 : AppSizes.phoneResultInset;
    final penalty = sc.hintPenalty;
    final map = _phoneResultMap(
      l,
      lang,
      s,
      r,
      PhoneResultMetrics.mapSize(
        PhoneResultMetrics.usable(context),
        landscape: landscape,
      ),
    );
    final barWidth = kmText == null || map.kmOnMap ? 46.0 : 78.0;
    return PhoneResultView(
      key: ValueKey('phone-result-${s.round!.roundId}'),
      landscape: landscape,
      semanticSummary: semantic,
      topBar: _phoneTopBar(l, lang, s, inResult: true),
      photo: _phonePhotoSlot(l, lang, s, _mobilePhoto(l, lang, s, result: r)),
      answer: _phoneAnswerCard(l, lang, s),
      score: _resultCardIn(
        PhoneScoreCard(
          blank: !_scoreTurned,
          animate: !_resultAnim.instant,
          boardShare: kmText == null || map.kmOnMap ? 0.5 : 0.36,
          scoreText: formatScore(sc.roundScore, lang),
          scoreSemantic:
              '${l.guessResultThisRound}: ${formatScore(sc.roundScore, lang)}',
          penaltyText: penalty > 0
              ? l.guessResultHintPenaltyShort(formatScore(penalty, lang))
              : null,
          time: InlineScoreBar(
            label: l.guessMobileTimeLabel,
            valueText: formatScore(sc.yearScore, lang),
            value: sc.yearScore,
            semanticLabel: l.guessResultTimeBarSemantic,
            fill: _resultAnim.bars,
            onDark: true,
            labelWidth: barWidth,
          ),
          place: InlineScoreBar(
            label: kmText == null || map.kmOnMap
                ? l.guessMobilePlaceLabel
                : l.guessMobilePlaceLabelKm(kmText),
            valueText: formatScore(sc.locationScore, lang),
            value: sc.locationScore,
            semanticLabel: l.guessResultPlaceBarSemantic,
            fill: _resultAnim.bars,
            onDark: true,
            labelWidth: barWidth,
          ),
        ),
      ),
      map: _phoneMapCard(
        _mobileMapBox(l, lang, s, result: r, resultConfig: map.config),
      ),
      error: _phoneError(l, s, side),
      actions: _phoneResultActions(context, l, lang, s, landscape: landscape),
    );
  }

  /// A round the server closed by time while the answer was never received
  /// (A5.3b): the same skeleton without the answer and the map.
  Widget _mobileTimedOut(
    BuildContext context,
    AppLocalizations l,
    String lang,
    GuessState s,
    bool landscape,
  ) {
    final side = landscape ? AppSpacing.s12 : AppSizes.phoneResultInset;
    return PhoneResultView(
      landscape: landscape,
      topBar: _phoneTopBar(l, lang, s, inResult: true),
      photo: _phonePhotoSlot(l, lang, s, _mobilePhoto(l, lang, s)),
      score: PhoneScoreCard(
        key: const ValueKey('timed-out-card'),
        scoreText: '0',
        minSlots: 1,
        scoreSemantic: l.guessResultTimedOut,
        time: null,
        place: null,
      ),
      extra: GuessSideCard(
        padding: const EdgeInsets.all(AppSizes.phoneResultCardPadding),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                l.guessResultTimedOut,
                style: AppTextStyles.sideTitleSmall,
              ),
            ),
            const SizedBox(height: AppSpacing.s6),
            Text(l.guessResultTimedOutBody, style: AppTextStyles.sideMuted),
          ],
        ),
      ),
      error: _phoneError(l, s, side),
      actions: PhoneActionRow(
        primaryLabel: s.isLastRound ? l.guessSeeResults : l.guessNextRound,
        onPrimary: s.advancing ? null : _onNextPressed,
        primaryFocusNode: _nextFocus,
        bottomPadding: landscape
            ? AppSizes.phoneActionTop
            : AppSizes.phoneActionBottom,
        topPadding: landscape ? AppSpacing.s8 : AppSizes.phoneActionTop,
        horizontalPadding: side,
      ),
    );
  }

  // ---- full-screen map (A12.4b) ----------------------------------------------

  /// The same map fills the screen. The address gets `?harita=1`, so the
  /// browser's back key shrinks the map instead of leaving the game.
  void _openPhoneMap() {
    if (_phoneMapOpen) return;
    _rebuild(() => _phoneMapOpen = true);
    if (!widget.mapInUrl) {
      GoRouter.maybeOf(context)?.go(AppRoutes.gameMap(widget.gameId));
    }
  }

  /// Shrink button, Esc, the back key or the round moving on.
  void _closePhoneMap({bool focusButton = true}) {
    if (!_phoneMapOpen) return;
    _rebuild(() => _phoneMapOpen = false);
    _dropMapFromUrl();
    if (!focusButton) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _expandFocus.requestFocus();
    });
  }

  void _dropMapFromUrl() {
    if (!widget.mapInUrl) return;
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    Router.neglect(context, () => router.go(AppRoutes.game(widget.gameId)));
  }

  // ---- hints sheet --------------------------------------------------------

  void _openHintsSheet(BuildContext context, {required bool readOnly}) {
    if (_sheetContext != null) return;
    _sheetReadOnly = readOnly;
    _sheetNavigator = Navigator.of(context);
    showMobileHintsSheet(
      context,
      gameId: widget.gameId,
      readOnly: readOnly,
      onBuilt: (c) => _sheetContext = c,
    ).whenComplete(() => _sheetContext = null);
  }

  /// Closes the hints sheet when the round moves on (submit, time up, next).
  void _closeHintsSheet() {
    final navigator = _sheetNavigator;
    final open = _sheetContext != null;
    _sheetContext = null;
    _sheetNavigator = null;
    if (open && navigator != null && navigator.mounted) {
      // Also safe while this screen is being disposed.
      scheduleMicrotask(() {
        if (navigator.mounted) navigator.maybePop();
      });
    }
  }
}
