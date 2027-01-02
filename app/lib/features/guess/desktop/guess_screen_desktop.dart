part of '../guess_screen.dart';

/// Desktop guess and round result (A12.2, `ekranlar/06_masaustu_yeni_duzen`):
/// the film column (photo in a white frame between two rows of holes) on the
/// left and the column of cards on the right. Guessing: status, "Ne zaman?",
/// "Nerede?" with the map, hint + "Tahmin et". Result: status, round score,
/// "Zaman", "Konum" with the map, "Sonraki tur". The page never scrolls.
extension _DesktopGuess on _GuessScreenState {
  Widget _desktopScreen(
    BuildContext context,
    AppLocalizations l,
    String lang,
    GuessState s,
  ) {
    final inResult = s.phase == GuessPhase.result;
    final m = DesktopGuessMetrics.of(
      MediaQuery.sizeOf(context),
      phase: inResult ? DesktopPhase.result : DesktopPhase.guessing,
    );
    final round = s.round!;
    if (_hintsCollapsedRound != round.roundId) {
      _hintsCollapsedRound = round.roundId;
      _hintsCollapsed = false;
      _resultHintsOpen = false;
    }
    final side = inResult
        ? _desktopResultSide(l, lang, s, m)
        : _desktopGuessSide(l, lang, s, m);
    return Scaffold(
      backgroundColor: AppColors.film,
      // Esc shrinks the enlarged map wherever the focus is on the page
      // (usually still on the enlarge button).
      body: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: (node, event) {
          if (_mapOpen &&
              !_mapClosing &&
              event is KeyDownEvent &&
              event.logicalKey == LogicalKeyboardKey.escape) {
            _closeMap();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        // A tap anywhere skips a running result sequence (A12.3); the tap
        // itself still reaches its target.
        child: Listener(
          onPointerDown: (_) => _skipResult(),
          child: Stack(
            key: _pageKey,
            fit: StackFit.expand,
            children: [
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: m.filmWidth,
                // Clipped only while frames slide (a clip layer at rest would
                // change the edge pixels of the holes).
                child: ClipRect(
                  clipBehavior: _slideFrom == null ? Clip.none : Clip.hardEdge,
                  child: _desktopFilm(l, lang, s, m),
                ),
              ),
              Positioned(
                right: DesktopGuessMetrics.margin,
                top: DesktopGuessMetrics.margin,
                bottom: DesktopGuessMetrics.margin,
                width: m.sideWidth,
                child: side,
              ),
              if (_mapOpen)
                Positioned.fill(
                  child: EnlargedMapFrame(
                    from: _mapFromRect ?? m.enlargedMapRect,
                    to: m.enlargedMapRect,
                    closing: _mapClosing,
                    onClosed: _finishCloseMap,
                    onEscape: _closeMap,
                    semanticLabel: l.whereExpandedPanelSemantic,
                    child: _desktopMapBox(l, lang, s),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// The film column (A12.3): the frames of the strip slide together with
  /// the holes when the next round starts; the new frame stays dark until
  /// its round (and photo) is there.
  Widget _desktopFilm(
    AppLocalizations l,
    String lang,
    GuessState s,
    DesktopGuessMetrics m,
  ) {
    final from = _slideFrom;
    final round = s.round!;
    final List<FilmSlideFrame> frames;
    if (from == null) {
      frames = [
        FilmSlideFrame(
          key: ValueKey('frame-${round.roundId}'),
          role: FilmSlideRole.resting,
          child: _desktopPhoto(l, lang, s, m),
        ),
      ];
    } else {
      final arrived = from.round?.roundId != round.roundId;
      frames = [
        FilmSlideFrame(
          key: ValueKey('frame-${from.round!.roundId}'),
          role: FilmSlideRole.outgoing,
          child: arrived
              ? _desktopPhoto(l, lang, from, m, tour: false)
              : _desktopPhoto(l, lang, s, m),
        ),
        FilmSlideFrame(
          key: ValueKey(arrived ? 'frame-${round.roundId}' : 'frame-dark'),
          role: FilmSlideRole.incoming,
          child: arrived ? _desktopPhoto(l, lang, s, m) : const _DarkFrame(),
        ),
      ];
    }
    final strip = FilmSlide(
      progress: _slideCurve,
      gap: DesktopGuessMetrics.margin,
      frames: frames,
    );
    return AnimatedBuilder(
      animation: _slideCurve,
      child: strip,
      builder: (context, child) => FilmFrame(
        key: const ValueKey('film-frame'),
        perforations: m.perforations,
        phase: from == null ? 0 : -_slideCurve.value * m.filmWidth,
        childPadding: EdgeInsets.only(
          left: DesktopGuessMetrics.margin,
          top: m.perforations ? 0 : DesktopGuessMetrics.margin,
          bottom: m.perforations ? 0 : DesktopGuessMetrics.margin,
        ),
        child: child!,
      ),
    );
  }

  // ---- photo ---------------------------------------------------------------

  Widget _desktopPhoto(
    AppLocalizations l,
    String lang,
    GuessState s,
    DesktopGuessMetrics m, {
    bool tour = true,
  }) {
    final round = s.round!;
    final urls = ref.watch(imageUrlBuilderProvider);
    final real = round.image.kind != 'ai';
    final inResult = s.phase == GuessPhase.result;
    final result = inResult ? s.result : null;
    const inset = AppSizes.photoOverlayInset;
    final photoWidth = m.photoRect.width;
    final placement = inResult
        ? PhotoControlsPlacement.topRight
        : (_mapOpen && !_mapClosing && m.photoControlsColumnWhenEnlarged
              ? PhotoControlsPlacement.bottomLeftColumn
              : PhotoControlsPlacement.bottomLeft);
    final help = tour ? _helpButton(l, s, overPhoto: true) : null;
    final imageFor = ref.watch(guessImageProviderProvider);
    final image = imageFor(round.image.urlFor(urls));
    // The light thumb of the same round is asked for together with the
    // full image and shows until the full one is decoded (A12.3).
    final preview = imageFor(
      round.image.urlFor(urls, variant: ImageVariant.thumb),
    );

    // Left overlay column: logo, kind, hints panel (guessing) or the hints
    // panel + answer card (result).
    final overlayWidth = math.max(
      0.0,
      math.min(
        inResult ? AppSizes.answerCardMaxWidth : AppSizes.hintsPanelMaxWidth,
        photoWidth - 2 * inset,
      ),
    );
    final hintLines = inResult
        ? _resultHintLines(l, lang, s)
        : _hintLines(l, lang, s);
    final showHints = inResult
        ? _resultHintsOpen && hintLines.isNotEmpty
        : hintLines.isNotEmpty;
    final overlay = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const PhotoOverlayBox(child: BrandLogo(size: 31)),
        const SizedBox(height: AppSpacing.s8),
        ImageKindBadge(
          kind: real ? ImageKind.real : ImageKind.ai,
          label: real ? l.guessKindReal : l.guessKindAi,
        ),
        if (showHints) ...[
          const SizedBox(height: AppSpacing.s10),
          Flexible(
            child: HintsPanel(
              hints: hintLines,
              title: inResult
                  ? l.guessMobileHintsButton
                  : l.guessHintsPanelTitle,
              semanticTitle: l.guessHintsTitle,
              collapsed: inResult ? false : _hintsCollapsed,
              onToggle: inResult
                  ? () => _setResultHintsOpen(false)
                  : _toggleHintsPanel,
              collapseLabel: l.guessHintsCollapse,
              expandLabel: l.guessHintsExpand,
              // While guessing, cards opened in this round slide in (the
              // first one too); the result's list shows at once.
              enterAfter: inResult
                  ? GuessState.maxHints
                  : s.round!.hints.length,
            ),
          ),
        ] else
          const Spacer(),
        if (inResult && result != null) ...[
          const SizedBox(height: AppSpacing.s10),
          _desktopAnswerCard(l, lang, s, result, compact: !m.perforations),
        ] else if (!inResult)
          // Room for the photo buttons under the panel.
          const SizedBox(height: PhotoStage.controlsHeight + AppSpacing.s12),
      ],
    );

    return Container(
      key: const ValueKey('photo-frame'),
      padding: const EdgeInsets.all(AppSizes.photoFrameBorder),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(
          AppRadius.card - AppSizes.photoFrameBorder,
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            KeyedSubtree(
              key: tour ? _tourPhotoKey : null,
              // The photo develops when it arrives late (A12.3).
              child: DevelopingPhoto(
                image: image,
                preview: preview,
                builder: (context, shown) => PhotoStage(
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
                  semanticLabel: inResult
                      ? l.guessPhotoSemantic
                      : '${l.guessPhotoSemantic}. ${l.guessPhotoTip}',
                  placement: placement,
                ),
              ),
            ),
            Positioned(
              left: inset,
              top: inset,
              bottom: inset,
              width: overlayWidth,
              child: overlay,
            ),
            if (help != null) Positioned(right: inset, top: inset, child: help),
          ],
        ),
      ),
    );
  }

  Widget _desktopAnswerCard(
    AppLocalizations l,
    String lang,
    GuessState s,
    GuessResult result, {
    required bool compact,
  }) {
    final a = result.answer;
    final title = _answerTitle(lang, a);
    final credit = [
      if (a.author != null && a.author!.trim().isNotEmpty) a.author!.trim(),
      if (a.license != null && a.license!.trim().isNotEmpty) a.license!.trim(),
    ].join(' · ');
    final story = result.story;
    return AnswerCard(
      eyebrow: _answerEyebrow(l, lang, a),
      place: title,
      years: _cardYears(l, lang, a),
      sourceLine: credit.isEmpty ? null : l.guessSourceCredit(credit),
      story: story?.textFor(lang),
      storyLabels: l.storyLabels,
      onOpenStorySource: storySourceOpener(ref, story),
      storyLines: compact ? 1 : 2,
      compact: compact,
      hintsLabel: s.resultHints.isEmpty ? null : l.guessMobileHintsButton,
      hintsOpen: _resultHintsOpen,
      onHints: () => _setResultHintsOpen(!_resultHintsOpen),
    );
  }

  List<HintLine> _resultHintLines(
    AppLocalizations l,
    String lang,
    GuessState s,
  ) => [
    for (final hint in s.resultHints)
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

  // ---- side column, guessing -----------------------------------------------

  GuessStatusCard _desktopStatus(
    AppLocalizations l,
    String lang,
    GuessState s,
    DesktopGuessMetrics m, {
    required bool inResult,
  }) {
    final round = s.round!;
    final total = s.game?.roundCount ?? 5;
    final score = formatScore(_shownTotal(s), lang);
    final remaining = inResult ? null : s.remaining;
    return GuessStatusCard(
      timeUrgent: _urgent(remaining),
      animateScore: !_resultAnim.instant,
      round: round.roundNumber,
      roundCount: total,
      scoreText: score,
      finalScoreText: _finalTotalText(s, lang),
      timeText: remaining == null
          ? null
          : _GuessScreenState._minuteText(remaining),
      height: m.tier.statusHeight,
      horizontalPadding: m.tier.lightPadding,
      labels: GuessStatusLabels(
        rounds: l.guessRoundBoxesSemantic(round.roundNumber, total),
        scoreCaption: l.guessScoreShort,
        scoreSemantic: l.guessScoreSemantic(score),
        timeSemantic: remaining == null
            ? null
            : l.guessTimeSemantic(
                _GuessScreenState._seconds(remaining) ~/ 60,
                _GuessScreenState._seconds(remaining) % 60,
              ),
      ),
    );
  }

  Widget _desktopGuessSide(
    AppLocalizations l,
    String lang,
    GuessState s,
    DesktopGuessMetrics m,
  ) {
    final t = m.tier;
    final submitting = s.phase == GuessPhase.submitting;
    final clock = ref.read(clockProvider);
    final wl = l.whereLabels;
    final pin = s.pin;
    final gap = SizedBox(height: t.gap);
    // The cards of a round that came in by a slide fade in (A12.3).
    final entered = _enteredRound == s.round!.roundId;
    Widget enter(String name, Widget child) => FadeSlideIn(
      key: ValueKey('in-$name-${s.round!.roundId}'),
      enabled: entered,
      child: child,
    );
    return Column(
      key: const ValueKey('guess-side'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        enter('status', _desktopStatus(l, lang, s, m, inResult: false)),
        gap,
        enter(
          'year',
          KeyedSubtree(
            key: _tourYearKey,
            // Touching the year card ends the year spin at once.
            child: Listener(
              onPointerDown: (_) => _stopSpin(),
              child: GuessSideCard(
                key: const ValueKey('year-card'),
                dark: true,
                padding: EdgeInsets.all(t.darkPadding),
                child: ValueListenableBuilder<int?>(
                  valueListenable: _spinYear,
                  builder: (context, spin, _) => YearPanel(
                    year: spin ?? s.year,
                    fastFlaps: spin != null,
                    maxYear: clock().year,
                    onChanged: (y) {
                      _stopSpin();
                      _controller.setYear(y);
                    },
                    flapHeight: m.flapHeight,
                    gap: t.gap,
                    showTitle: t.titles,
                    showPoints: t.points,
                    labels: YearPanelLabels(
                      year: l.yearSliderLabels,
                      flapSemantic: l.guessYearFlapSemantic,
                      points: l.yearSliderMaxPoints,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        gap,
        Expanded(
          child: KeyedSubtree(
            key: _tourMapKey,
            child: GuessSideCard(
              key: const ValueKey('where-card'),
              padding: EdgeInsets.all(t.lightPadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  enter(
                    'where',
                    WhereHeader(
                      title: wl.title,
                      showTitle: t.titles,
                      points: t.points ? l.whereMaxPoints : null,
                      place: pin == null
                          ? l.guessMapHintClick
                          : (_place ?? formatCoordinate(pin, wl.coordinates)),
                    ),
                  ),
                  SizedBox(height: m.innerGap),
                  Expanded(child: _mapSlot(l, lang, s)),
                ],
              ),
            ),
          ),
        ),
        if (s.actionError != null) ...[gap, _ErrorStrip(error: s.actionError!)],
        gap,
        SizedBox(
          height: t.actionHeight,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (s.showHintButton) ...[
                SizedBox(
                  width: m.hintIconOnly
                      ? AppSizes.desktopHintWidthIcon
                      : AppSizes.desktopHintWidth,
                  child: AppButton(
                    key: const ValueKey('dock-hint'),
                    label: m.hintIconOnly
                        ? ''
                        : '${l.guessHintButton} ${l.guessHintCost}',
                    semanticLabel: l.guessHintAction(
                      GameRules.hintPenaltyPoints,
                    ),
                    variant: AppButtonVariant.surface,
                    size: AppButtonSize.heroAside,
                    height: t.actionHeight,
                    fullWidth: true,
                    leadingIcon: m.hintIconOnly ? LucideIcons.lightbulb : null,
                    onPressed: s.canRevealHint ? _controller.revealHint : null,
                  ),
                ),
                const SizedBox(width: AppSpacing.s12),
              ],
              Expanded(
                child: KeyedSubtree(
                  key: _tourSubmitKey,
                  child: AppButton(
                    key: const ValueKey('dock-submit'),
                    label: submitting ? l.guessSubmitting : l.guessSubmit,
                    size: AppButtonSize.hero,
                    height: t.actionHeight,
                    fullWidth: true,
                    onPressed: s.canSubmit ? () => _controller.submit() : null,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// The map's place in the side column: the map itself, or a placeholder
  /// while it is enlarged over the photo (one map instance).
  Widget _mapSlot(AppLocalizations l, String lang, GuessState s) {
    // A round that follows a result: a cover hides the map until the old
    // pins, captions and line are gone and the camera is back at the
    // opening view, drawn at least once (A12.3; at most
    // AppMotion.mapCoverMaxWait; the platform view itself is never faded).
    final cover =
        s.phase != GuessPhase.result && _coverRound == s.round?.roundId;
    return KeyedSubtree(
      key: _mapSlotKey,
      child: Stack(
        fit: StackFit.expand,
        children: [
          _mapSlotContent(l, lang, s),
          if (cover)
            FadingCover(
              key: ValueKey('map-cover-${s.round!.roundId}'),
              color: AppColors.surfaceRaised,
              borderRadius: BorderRadius.circular(AppRadius.input),
              waitFor: _mapController.settled,
            ),
        ],
      ),
    );
  }

  Widget _mapSlotContent(AppLocalizations l, String lang, GuessState s) {
    return KeyedSubtree(
      child: _mapOpen
          ? Container(
              key: const ValueKey('map-slot-placeholder'),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.surfaceRaised,
                borderRadius: BorderRadius.circular(AppRadius.input),
              ),
              child: Text(
                l.whereLabels.expandedPlaceholder ?? '',
                style: AppTextStyles.sideMuted,
                textAlign: TextAlign.center,
              ),
            )
          : _desktopMapBox(l, lang, s),
    );
  }

  Widget _desktopMapBox(AppLocalizations l, String lang, GuessState s) {
    final wl = l.whereLabels;
    final inResult = s.phase == GuessPhase.result;
    final result = inResult ? s.result : null;
    final pin = s.pin;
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
    final canEnlarge =
        (s.phase == GuessPhase.playing || result != null) && !_mapClosing;
    final enlarged = _mapOpen && !_mapClosing;
    return WhereMapBox(
      key: _mapKey,
      config: result != null
          ? _resultMapConfig(
              l,
              lang,
              s,
              result,
              large: enlarged,
              zoomButtons: enlarged,
            )
          : buildWhereMapConfig(
              selected: pin,
              result: null,
              regionId: s.meta?.regionId,
              languageCode: lang,
              onChanged: _controller.setPin,
              worldCamera: worldOpeningCamera,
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
      // A12.3: no +/- on the small result map (room for both pins); the
      // enlarged panel keeps them, wheel and keyboard always zoom.
      showZoomButtons: result == null || enlarged,
      interactive: result == null && s.phase == GuessPhase.playing,
      onDropAtCenter: _controller.setPin,
      focusRingInside: true,
      borderRadius: AppRadius.input,
      zoomButtonSize: AppIconButtonSize.medium44,
      expandButton: canEnlarge
          ? AppIconButton(
              key: const ValueKey('map-enlarge'),
              icon: enlarged ? LucideIcons.minimize2 : LucideIcons.maximize2,
              semanticLabel: enlarged ? l.guessMapShrink : l.whereExpand,
              size: AppIconButtonSize.medium44,
              focusNode: _expandFocus,
              onPressed: enlarged ? _closeMap : _openMap,
            )
          : null,
    );
  }

  // ---- side column, result -------------------------------------------------

  Widget _desktopResultSide(
    AppLocalizations l,
    String lang,
    GuessState s,
    DesktopGuessMetrics m,
  ) {
    final t = m.tier;
    final r = s.result;
    final gap = SizedBox(height: t.gap);
    final next = SizedBox(
      height: t.actionHeight,
      child: AppButton(
        key: const ValueKey('next-round'),
        label: s.isLastRound ? l.guessSeeResults : l.guessNextRound,
        onPressed: s.advancing ? null : _onNextPressed,
        focusNode: _nextFocus,
        size: AppButtonSize.hero,
        height: t.actionHeight,
        fullWidth: true,
      ),
    );
    final error = s.actionError == null
        ? null
        : [gap, _ErrorStrip(error: s.actionError!)];

    if (r == null) {
      // Closed by time on the server, the answer never came (A5.3b).
      return Column(
        key: const ValueKey('result-side'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _desktopStatus(l, lang, s, m, inResult: true),
          gap,
          GuessSideCard(
            key: const ValueKey('timed-out-card'),
            dark: true,
            padding: EdgeInsets.all(t.darkPadding),
            child: RoundScorePanel(
              scoreText: '0',
              semanticLabel: l.guessResultTimedOut,
              outOf: l.guessResultOutOf,
              flapHeight: m.flapHeight,
            ),
          ),
          gap,
          // Fills the column down to "Sonraki tur", content centred.
          Expanded(
            child: GuessSideCard(
              key: const ValueKey('timed-out-message'),
              padding: EdgeInsets.all(t.lightPadding),
              child: Center(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        LucideIcons.clock,
                        size: AppSizes.timedOutIcon,
                        color: AppColors.accentText,
                      ),
                      const SizedBox(height: AppSpacing.s12),
                      Semantics(
                        header: true,
                        child: Text(
                          l.guessResultTimedOut,
                          style: AppTextStyles.sideTitle,
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.s6),
                      Text(
                        l.guessResultTimedOutBody,
                        style: AppTextStyles.sideMuted,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          ...?error,
          gap,
          next,
        ],
      );
    }

    final sc = r.score;
    final a = r.answer;
    final guess = r.guess;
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
    final verdictShort = switch (verdict.kind) {
      YearVerdictKind.exact => l.guessExactHitShort,
      YearVerdictKind.inRange => l.guessInRangeShort,
      YearVerdictKind.off => l.guessYearsOffShort(verdict.years),
      YearVerdictKind.none => l.guessNoGuessShort,
    };
    final fullYearSummary = verdict.recentPeriod
        ? '$verdictText ${l.guessRecentTolerance}'
        : verdictText;
    final layout = TimelineLayout.compute(
      guessYear: guess?.year,
      answerMin: a.yearMin,
      answerMax: a.yearMax,
      maxYear: ref.read(clockProvider)().year,
    );
    final km = guess == null
        ? null
        : (sc.distanceKm ?? haversineKm(guess.point, a.point));
    final kmText = km == null ? null : formatScore(km.round(), lang);
    final summaryText = kmText == null
        ? l.guessNoGuess
        : l.guessDistanceAway(kmText);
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
    final penalty = sc.hintPenalty;
    final small = t.smallTitles;

    return Semantics(
      key: const ValueKey('result-side'),
      container: true,
      explicitChildNodes: true,
      label: semantic,
      // "+945" is the column's top layer: it hangs under the total, over
      // the gap and the edge of the next card (A12.3).
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _desktopStatus(l, lang, s, m, inResult: true),
              gap,
              _resultCardIn(
                GuessSideCard(
                  key: const ValueKey('round-score-card'),
                  dark: true,
                  padding: EdgeInsets.all(t.darkPadding),
                  child: RoundScorePanel(
                    blank: !_scoreTurned,
                    animate: !_resultAnim.instant,
                    scoreText: formatScore(sc.roundScore, lang),
                    semanticLabel:
                        '${l.guessResultThisRound} ${formatScore(sc.roundScore, lang)}',
                    outOf: l.guessResultOutOf,
                    flapHeight: m.flapHeight,
                    penaltyText: penalty > 0
                        ? l.guessResultHintPenaltyShort(
                            formatScore(penalty, lang),
                          )
                        : null,
                  ),
                ),
              ),
              gap,
              _resultCardIn(
                GuessSideCard(
                  key: const ValueKey('time-result-card'),
                  padding: EdgeInsets.all(t.lightPadding),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ResultPartHeader(
                        title: l.guessResultTimeTitle,
                        valueText: l.guessResultPartOf(
                          formatScore(sc.yearScore, lang),
                        ),
                        score: sc.yearScore,
                        barSemanticLabel: l.guessResultTimeBarSemantic,
                        small: small,
                        note: verdictShort,
                        noteKey: const ValueKey('year-verdict'),
                        fill: _resultAnim.bars,
                      ),
                      if (t.timeline) ...[
                        const SizedBox(height: AppSpacing.s10),
                        SizedBox(
                          height: AppSizes.resultTimelineHeight,
                          child: TimelineBar(
                            key: const ValueKey('result-timeline'),
                            layout: layout,
                            texts: TimelineTexts(
                              guessCaption: l.guessTimelineGuess,
                              actualCaption: l.guessTimelineActual,
                              guessYear: guess == null
                                  ? null
                                  : _yearText(l, guess.year),
                              actualYear: _answerYears(l, a),
                              axisStart: _yearText(l, layout.axisMin),
                              axisEnd: _yearText(l, layout.axisMax),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              gap,
              Expanded(
                child: GuessSideCard(
                  key: const ValueKey('place-result-card'),
                  padding: EdgeInsets.all(t.lightPadding),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _resultCardIn(
                        ResultPartHeader(
                          fill: _resultAnim.bars,
                          title: l.guessResultPlaceTitle,
                          valueText: l.guessResultPartOf(
                            formatScore(sc.locationScore, lang),
                          ),
                          score: sc.locationScore,
                          barSemanticLabel: l.guessResultPlaceBarSemantic,
                          small: small,
                          note: kmText == null
                              ? l.guessNoGuessShort
                              : l.guessDistanceAwayShort(kmText),
                          noteKey: const ValueKey('distance-note'),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.s10),
                      Expanded(
                        child: Semantics(
                          value: summaryText,
                          child: _mapSlot(l, lang, s),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              ...?error,
              gap,
              next,
            ],
          ),
          if (_gainShown)
            Positioned(
              right: m.tier.lightPadding,
              top: m.tier.statusHeight - AppSpacing.s8,
              child: ScoreGainBadge(
                text: _gainText(lang, s),
                onDone: _hideGain,
              ),
            ),
        ],
      ),
    );
  }
}

/// The next round's frame before its round is there: the white border
/// around an empty dark frame (A12.3).
class _DarkFrame extends StatelessWidget {
  const _DarkFrame();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('dark-frame'),
      padding: const EdgeInsets.all(AppSizes.photoFrameBorder),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(
          AppRadius.card - AppSizes.photoFrameBorder,
        ),
        child: const ColoredBox(color: AppColors.film, child: FilmWaitSweep()),
      ),
    );
  }
}

/// Inline error of the last action, on a white strip in the side column
/// (the film ground is too dark for the danger colour).
class _ErrorStrip extends StatelessWidget {
  const _ErrorStrip({required this.error});

  final GameError error;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('action-error-strip'),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s12,
        vertical: AppSpacing.s8,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: _InlineError(error: error),
    );
  }
}
