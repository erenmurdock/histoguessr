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
      // A12.2: the guess screen's body is the navy dock.
      // A12.2: the guess screen's body is the navy dock; the result sits on
      // the page background.
      backgroundColor: guessing ? AppColors.dock : AppColors.background,
      // There is no text input on these screens: the page never resizes.
      resizeToAvoidBottomInset: false,
      body: body,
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
      actionError: s.actionError == null ? null : l.messageFor(s.actionError!),
      tourYearKey: _tourYearKey,
      tourSubmitKey: _tourSubmitKey,
      tourPlaceTabKey: _tourPlaceTabKey,
    );
  }

  Widget _phoneAnswerCard(AppLocalizations l, String lang, GuessState s) {
    final r = s.result!;
    final a = r.answer;
    final title = (lang == 'tr' ? a.resultTitleTr : a.resultTitleEn) ?? '';
    final credit = [
      if (a.author != null && a.author!.trim().isNotEmpty) a.author!.trim(),
      if (a.license != null && a.license!.trim().isNotEmpty) a.license!.trim(),
    ].join(' · ');
    return AnswerCard(
      eyebrow: l.guessCorrectAnswer,
      place: title,
      years: _answerYears(l, a),
      sourceLine: credit.isEmpty ? null : l.guessSourceCredit(credit),
      compact: true,
    );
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
    final m = PhoneGuessMetrics.of(
      MediaQuery.sizeOf(context),
      landscape: landscape,
    );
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
      onPrimary: _controller.nextRound,
      primaryFocusNode: _nextFocus,
      asideLabel: asideLabel,
      asideText: asideText,
      asideIcon: asideIcon,
      onAside: onAside,
      asideCount: story == null ? s.resultHints.length : 0,
      bottomPadding: m.actionBottom,
      topPadding: landscape ? AppSpacing.s8 : AppSizes.phoneActionTop,
      horizontalPadding: landscape ? AppSpacing.s12 : AppSizes.phoneSideInset,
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

    final window = MediaQuery.sizeOf(context);
    final side = landscape ? AppSpacing.s12 : AppSizes.phoneSideInset;
    final penalty = sc.hintPenalty;
    return AnimatedBuilder(
      animation: _resultAnim.score,
      builder: (context, _) {
        final p = _resultAnim.score.value;
        int part(int v) => (v * p).round();
        return PhoneResultView(
          key: ValueKey('phone-result-${s.round!.roundId}'),
          landscape: landscape,
          semanticSummary: semantic,
          topBar: _phoneTopBar(l, lang, s, inResult: true),
          photo: _mobilePhoto(l, lang, s, result: r),
          answer: _phoneAnswerCard(l, lang, s),
          score: PhoneScoreCard(
            scoreText: formatScore(sc.roundScore, lang),
            scoreSemantic:
                '${l.guessResultThisRound}: ${formatScore(sc.roundScore, lang)}',
            caption: l.guessPointsThisRound,
            flapHeight: PhoneResultView.flapHeight(
              window,
              landscape: landscape,
            ),
            compact: landscape,
            penaltyText: penalty > 0
                ? l.guessResultHintPenaltyShort(formatScore(penalty, lang))
                : null,
            time: DockScoreBar(
              label: l.guessMobileTimeLabel,
              valueText: formatScore(part(sc.yearScore), lang),
              value: part(sc.yearScore),
              semanticLabel: l.guessResultTimeBarSemantic,
            ),
            place: DockScoreBar(
              label: kmText == null
                  ? l.guessMobilePlaceLabel
                  : l.guessMobilePlaceLabelKm(kmText),
              valueText: formatScore(part(sc.locationScore), lang),
              value: part(sc.locationScore),
              semanticLabel: l.guessResultPlaceBarSemantic,
            ),
          ),
          map: _phoneMapCard(_mobileMapBox(l, lang, s, result: r)),
          error: _phoneError(l, s, side),
          actions: _phoneResultActions(
            context,
            l,
            lang,
            s,
            landscape: landscape,
          ),
        );
      },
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
    final window = MediaQuery.sizeOf(context);
    final side = landscape ? AppSpacing.s12 : AppSizes.phoneSideInset;
    final m = PhoneGuessMetrics.of(window, landscape: landscape);
    return PhoneResultView(
      landscape: landscape,
      topBar: _phoneTopBar(l, lang, s, inResult: true),
      photo: _mobilePhoto(l, lang, s),
      score: PhoneScoreCard(
        key: const ValueKey('timed-out-card'),
        scoreText: '0',
        minSlots: 1,
        scoreSemantic: l.guessResultTimedOut,
        caption: l.guessPointsThisRound,
        flapHeight: PhoneResultView.flapHeight(window, landscape: landscape),
        compact: landscape,
        time: null,
        place: null,
      ),
      extra: GuessSideCard(
        padding: const EdgeInsets.all(AppSizes.phoneResultCardPadding),
        child: Column(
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
        onPrimary: _controller.nextRound,
        primaryFocusNode: _nextFocus,
        bottomPadding: m.actionBottom,
        topPadding: landscape ? AppSpacing.s8 : AppSizes.phoneActionTop,
        horizontalPadding: side,
      ),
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
