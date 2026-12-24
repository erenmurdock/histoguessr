part of '../guess_screen.dart';

/// Desktop guess phase (A12.2): full-width photo with white boxes over it,
/// the corner map card, the hints panel and the navy dock.
extension _DesktopGuess on _GuessScreenState {
  Widget _desktopGuessing(
    BuildContext context,
    AppLocalizations l,
    String lang,
    GuessState s,
  ) {
    final m = DesktopGuessMetrics.of(MediaQuery.sizeOf(context));
    final submitting = s.phase == GuessPhase.submitting;
    final clock = ref.read(clockProvider);
    return Scaffold(
      backgroundColor: AppColors.film,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) =>
                  _desktopPhotoArea(context, l, lang, s, m, box.biggest),
            ),
          ),
          if (s.actionError != null)
            Container(
              key: const ValueKey('action-error-strip'),
              color: AppColors.surface,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSizes.overlayInsetX,
                vertical: AppSpacing.s10,
              ),
              child: _InlineError(error: s.actionError!),
            ),
          GuessDock(
            metrics: m,
            year: s.year,
            maxYear: clock().year,
            onYearChanged: _controller.setYear,
            labels: GuessDockLabels(
              year: l.yearSliderLabels,
              yearFlapSemantic: l.guessYearFlapSemantic,
              hintCost: l.guessHintCost,
              hintAction: l.guessHintAction(GameRules.hintPenaltyPoints),
              submit: submitting ? l.guessSubmitting : l.guessSubmit,
            ),
            showHint: s.showHintButton,
            onHint: s.canRevealHint ? _controller.revealHint : null,
            onSubmit: s.canSubmit ? () => _controller.submit() : null,
            yearKey: _tourYearKey,
            submitKey: _tourSubmitKey,
          ),
        ],
      ),
    );
  }

  Widget _desktopPhotoArea(
    BuildContext context,
    AppLocalizations l,
    String lang,
    GuessState s,
    DesktopGuessMetrics m,
    Size area,
  ) {
    final round = s.round!;
    final urls = ref.watch(imageUrlBuilderProvider);
    final real = round.image.kind != 'ai';
    if (_hintsCollapsedRound != round.roundId) {
      _hintsCollapsedRound = round.roundId;
      _hintsCollapsed = false;
    }
    const inset = AppSizes.overlayInsetX;
    const top = AppSizes.overlayInsetY;
    const underTop = top + AppSizes.overlayBoxHeight + AppSpacing.s8;
    const hintsBottom =
        AppSizes.overlayInsetX + PhotoStage.controlsHeight + AppSpacing.s12;
    return Stack(
      fit: StackFit.expand,
      children: [
        KeyedSubtree(
          key: _tourPhotoKey,
          child: PhotoStage(
            key: ValueKey('photo-${round.roundId}'),
            image: ref.watch(guessImageProviderProvider)(
              round.image.urlFor(urls),
            ),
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
            semanticLabel: '${l.guessPhotoSemantic}. ${l.guessPhotoTip}',
          ),
        ),
        Positioned(
          left: inset,
          top: underTop,
          bottom: hintsBottom,
          width: AppSizes.hintsPanelMaxWidth,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ImageKindBadge(
                kind: real ? ImageKind.real : ImageKind.ai,
                label: real ? l.guessKindReal : l.guessKindAi,
              ),
              if (s.hints.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.s10),
                Flexible(
                  child: HintsPanel(
                    hints: _hintLines(l, lang, s),
                    title: l.guessHintsPanelTitle,
                    semanticTitle: l.guessHintsTitle,
                    collapsed: _hintsCollapsed,
                    onToggle: _toggleHintsPanel,
                    collapseLabel: l.guessHintsCollapse,
                    expandLabel: l.guessHintsExpand,
                  ),
                ),
              ],
            ],
          ),
        ),
        // The map card stays over the hints panel when it is enlarged.
        Positioned(
          right: inset,
          bottom: AppSizes.overlayInsetY,
          child: _cornerMap(l, lang, s, area),
        ),
        Positioned(
          left: inset,
          right: inset,
          top: top,
          height: AppSizes.overlayBoxHeight,
          child: _desktopTopBoxes(l, lang, s, m),
        ),
      ],
    );
  }

  Widget _cornerMap(AppLocalizations l, String lang, GuessState s, Size area) {
    final wl = l.whereLabels;
    final pin = s.pin;
    final playing = s.phase == GuessPhase.playing;
    final value = pin == null
        ? wl.noPin
        : (_place == null
              ? formatCoordinate(pin, wl.coordinates)
              : '$_place, ${formatCoordinate(pin, wl.coordinates)}');
    return CornerMapCard(
      controller: _mapController,
      area: area,
      limit: DesktopGuessMetrics.cornerMapLimit(area),
      resetKey: s.round?.roundId,
      enabled: playing,
      enlargeFocusNode: _expandFocus,
      placeText: pin == null
          ? wl.hint
          : (_place ?? formatCoordinate(pin, wl.coordinates)),
      labels: CornerMapLabels(
        title: wl.title,
        enlarge: wl.expand ?? l.whereExpand,
        shrink: l.guessMapShrink,
      ),
      map: (context, enlargeButton) => WhereMapBox(
        key: _mapKey,
        config: buildWhereMapConfig(
          selected: pin,
          result: null,
          regionId: s.meta?.regionId,
          languageCode: lang,
          onChanged: _controller.setPin,
        ),
        mapBuilder: ref.watch(guessMapBuilderProvider),
        controller: _mapController,
        semanticLabel: wl.mapSemanticLabel,
        semanticValue: value,
        semanticHint: wl.mapSemanticHint,
        zoomInLabel: wl.zoomIn,
        zoomOutLabel: wl.zoomOut,
        interactive: playing,
        onDropAtCenter: _controller.setPin,
        expandButton: enlargeButton,
        focusRingInside: true,
        borderRadius: AppRadius.input,
        zoomButtonSize: AppIconButtonSize.medium44,
      ),
    );
  }

  Widget _desktopTopBoxes(
    AppLocalizations l,
    String lang,
    GuessState s,
    DesktopGuessMetrics m,
  ) {
    final round = s.round!;
    final game = s.game;
    final remaining = s.remaining;
    final captions = !m.narrow;
    Widget caption(String text) => Padding(
      padding: const EdgeInsets.only(right: AppSpacing.s10),
      child: ExcludeSemantics(
        child: Text(text, style: AppTextStyles.overlayLabel),
      ),
    );
    final total = game?.totalScore ?? 0;
    final help = _helpButton(l, s, overPhoto: true);
    return CustomMultiChildLayout(
      delegate: _TopBoxesLayout(),
      children: [
        LayoutId(
          id: _TopBox.logo,
          child: const PhotoOverlayBox(child: BrandLogo(size: 31)),
        ),
        if (game != null)
          LayoutId(
            id: _TopBox.rounds,
            child: PhotoOverlayBox(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s10),
              child: RoundBoxes(
                current: round.roundNumber,
                total: game.roundCount,
                semanticLabel: l.guessRoundBoxesSemantic(
                  round.roundNumber,
                  game.roundCount,
                ),
              ),
            ),
          ),
        LayoutId(
          id: _TopBox.right,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              PhotoOverlayBox(
                key: const ValueKey('score-box'),
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (captions) caption(l.guessScoreShort),
                    FlapNumber(
                      key: const ValueKey('score-flaps'),
                      text: formatScore(total, lang),
                      minSlots: 5,
                      size: FlapSize.small,
                      separatorColor: AppColors.textPrimary,
                      semanticLabel: l.guessScoreSemantic(
                        formatScore(total, lang),
                      ),
                    ),
                  ],
                ),
              ),
              if (remaining != null) ...[
                const SizedBox(width: AppSpacing.s12),
                PhotoOverlayBox(
                  key: const ValueKey('time-box'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.s12,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (captions) caption(l.guessTimeShort),
                      FlapNumber(
                        key: const ValueKey('time-flaps'),
                        text: _GuessScreenState._minuteText(remaining),
                        minSlots: 3,
                        size: FlapSize.small,
                        separatorColor: AppColors.textPrimary,
                        semanticLabel: l.guessTimeSemantic(
                          _GuessScreenState._seconds(remaining) ~/ 60,
                          _GuessScreenState._seconds(remaining) % 60,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (help != null) ...[
                const SizedBox(width: AppSpacing.s12),
                PhotoOverlayBox(
                  padding: const EdgeInsets.symmetric(
                    horizontal:
                        (AppSizes.overlayBoxHeight -
                            AppSizes.photoControlHeight) /
                        2,
                  ),
                  child: help,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

enum _TopBox { logo, rounds, right }

/// Logo left, the right group right, the round boxes centred on the photo;
/// when the centre would touch a neighbour they sit 14 px after the logo.
class _TopBoxesLayout extends MultiChildLayoutDelegate {
  @override
  void performLayout(Size size) {
    final loose = BoxConstraints.loose(size);
    var logo = Size.zero;
    var right = Size.zero;
    if (hasChild(_TopBox.logo)) {
      logo = layoutChild(_TopBox.logo, loose);
      positionChild(_TopBox.logo, Offset.zero);
    }
    if (hasChild(_TopBox.right)) {
      right = layoutChild(_TopBox.right, loose);
      positionChild(_TopBox.right, Offset(size.width - right.width, 0));
    }
    if (hasChild(_TopBox.rounds)) {
      final rounds = layoutChild(_TopBox.rounds, loose);
      const gap = AppSpacing.s14;
      var x = (size.width - rounds.width) / 2;
      final minX = logo.width + gap;
      final maxX = size.width - right.width - gap - rounds.width;
      if (x < minX || x > maxX) x = minX;
      positionChild(_TopBox.rounds, Offset(x, 0));
    }
  }

  @override
  bool shouldRelayout(_TopBoxesLayout oldDelegate) => false;
}
