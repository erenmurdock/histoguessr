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
          ? _mobileTimedOut(l, lang, s)
          : _mobileResult(context, l, lang, s, landscape);
    } else {
      body = _mobileGuessing(context, l, lang, s, landscape);
    }
    final guessing = s.phase != GuessPhase.result;
    return Scaffold(
      // A12.2: the guess screen's body is the navy dock.
      backgroundColor: guessing ? AppColors.dock : AppColors.background,
      // There is no text input on these screens: the page never resizes.
      resizeToAvoidBottomInset: false,
      body: body,
    );
  }

  MobileTopBar _mobileTopBar(
    AppLocalizations l,
    String lang,
    GuessState s, {
    required bool inResult,
  }) {
    final round = s.round!;
    final game = s.game;
    final total = game?.roundCount ?? 5;
    final remaining = s.remaining;
    final timed = remaining != null && !inResult;
    return MobileTopBar(
      roundText: inResult
          ? l.guessRoundCompleted(round.roundNumber, total)
          : '${l.guessRoundLabel} ${l.guessRoundValue(round.roundNumber, total)}',
      scoreLabel: l.guessScoreLabel,
      scoreText: formatScore(game?.totalScore ?? 0, lang),
      timeText: timed ? _GuessScreenState._clockText(remaining) : null,
      help: inResult ? null : _helpButton(l, s),
      timeSemanticLabel: timed
          ? l.guessTimeSemantic(
              _GuessScreenState._seconds(remaining) ~/ 60,
              _GuessScreenState._seconds(remaining) % 60,
            )
          : null,
    );
  }

  /// Top row of the phone guess screen (A12.2).
  Widget _phoneTopBar(AppLocalizations l, String lang, GuessState s) {
    final round = s.round!;
    final game = s.game;
    final total = game?.roundCount ?? 5;
    final remaining = s.remaining;
    final score = formatScore(game?.totalScore ?? 0, lang);
    return PhoneTopBar(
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
  }

  Widget _mobilePhoto(
    AppLocalizations l,
    String lang,
    GuessState s, {
    GuessResult? result,
  }) {
    final round = s.round!;
    final real = round.image.kind != 'ai';
    return KeyedSubtree(
      key: _tourPhotoKey,
      child: ZoomablePhoto(
        key: ValueKey('photo-${round.roundId}'),
        mobile: true,
        image: ref.watch(guessImageProviderProvider)(
          round.image.urlFor(ref.watch(imageUrlBuilderProvider)),
        ),
        labels: l.zoomablePhotoLabels,
        semanticLabel: '${l.guessPhotoSemantic}. ${l.guessPhotoTip}',
        caption: result == null ? null : _answerCaption(l, lang, result),
        topLeft: ImageKindBadge(
          kind: real ? ImageKind.real : ImageKind.ai,
          label: real ? l.guessKindReal : l.guessKindAi,
        ),
        topRight: result == null ? _helpButton(l, s, overPhoto: true) : null,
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
      borderRadius: result == null ? AppRadius.flap : AppRadius.card,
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
    return MobileGuessView(
      key: ValueKey('mobile-guess-${round.roundId}'),
      landscape: landscape,
      topBar: _phoneTopBar(l, lang, s),
      photo: _mobilePhoto(l, lang, s),
      mapBox: _mobileMapBox(l, lang, s),
      year: s.year,
      maxYear: ref.read(clockProvider)().year,
      onYearChanged: _controller.setYear,
      yearLabels: l.yearSliderLabels,
      yearFlapSemantic: l.guessYearFlapSemantic,
      yearTabLabel: l.guessMobileTabWhen,
      yearTabValue: _yearText(l, s.year),
      placeTabLabel: l.guessMobileTabWhere,
      placeTabValue: _mobilePinValue(l, s),
      tabsSemantic: l.guessMobileTabsSemantic,
      placeText: pin == null
          ? wl.hint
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
      actionError: s.actionError == null ? null : l.messageFor(s.actionError!),
      tourYearKey: _tourYearKey,
      tourSubmitKey: _tourSubmitKey,
    );
  }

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
    final placeDetail = kmText == null
        ? l.guessNoGuess
        : l.guessMobileKm(kmText);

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

    final penalty = sc.hintPenalty;
    return MobileResultView(
      landscape: landscape,
      topBar: _mobileTopBar(l, lang, s, inResult: true),
      photo: _mobilePhoto(l, lang, s, result: r),
      mapBox: _mobileMapBox(l, lang, s, result: r),
      score: sc.roundScore,
      scoreOutOf: l.guessResultOutOf,
      progress: _resultAnim.score,
      languageCode: lang,
      semanticSummary: semantic,
      rows: [
        MobileBreakdownRow(
          label: l.guessMobileTimeLabel,
          detail: yearDetail,
          points: sc.yearScore,
          maxPoints: 5000,
          barSemanticLabel: l.guessResultTimeBarSemantic,
        ),
        MobileBreakdownRow(
          label: l.guessMobilePlaceLabel,
          detail: placeDetail,
          points: sc.locationScore,
          maxPoints: 5000,
          barSemanticLabel: l.guessResultPlaceBarSemantic,
        ),
      ],
      penaltyLabel: penalty > 0 ? l.guessMobileHintPenaltyLabel : null,
      penaltyText: penalty > 0 ? '−${formatScore(penalty, lang)}' : null,
      nextLabel: s.isLastRound ? l.guessSeeResults : l.guessNextRound,
      onNext: _controller.nextRound,
      nextFocusNode: _nextFocus,
      hintsLabel: l.guessMobileHintsButton,
      // A11.1: every hint card of the closed round (also in the Daily).
      onHints: s.resultHints.isEmpty
          ? null
          : () => _openHintsSheet(context, readOnly: true),
      hintCount: s.resultHints.length,
      errorText: s.actionError == null ? null : l.messageFor(s.actionError!),
      story: r.story == null
          ? null
          : StoryCard(
              labels: l.storyLabels,
              text: r.story!.textFor(lang),
              previewLines: MobileResultView.storyPreviewLines,
              onOpenSource: storySourceOpener(ref, r.story),
            ),
    );
  }

  /// A round the server closed by time while the answer was never received
  /// (A5.3b): no photo, no map; the regular "time is up" card.
  Widget _mobileTimedOut(AppLocalizations l, String lang, GuessState s) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _mobileTopBar(l, lang, s, inResult: true),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSizes.mobileSidePadding),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppSizes.mobileContentMaxWidth,
                ),
                child: RoundResultFallback(
                  isLastRound: s.isLastRound,
                  onNext: _controller.nextRound,
                  nextFocusNode: _nextFocus,
                  errorText: s.actionError == null
                      ? null
                      : l.messageFor(s.actionError!),
                ),
              ),
            ),
          ),
        ),
      ],
    );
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
