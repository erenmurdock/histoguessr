import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/app_router.dart';
import '../../core/api/game_error.dart';
import '../../core/api/models/summary_models.dart';
import '../../core/format/score_format.dart';
import '../../core/auth/return_path.dart';
import '../../core/providers.dart';
import '../../core/storage/image_variant.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_page_theme.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/film_header.dart';
import '../../core/widgets/film_notice.dart';
import '../../core/widgets/flap_number.dart';
import '../../core/widgets/focus_ring_ground.dart';
import '../../core/widgets/round_photo_cards.dart';
import '../../core/widgets/score_card.dart';
import '../../core/widgets/skeleton_box.dart';
import '../../core/widgets/story_card.dart';
import '../../core/year/answer_title.dart';
import '../../core/year/year_scale.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/game_error_l10n.dart';
import '../../l10n/story_labels_l10n.dart';
import '../guess/guess_providers.dart';
import '../play_setup/play_setup_controller.dart';
import '../play_setup/play_setup_state.dart';
import 'game_over_providers.dart';
import 'open_story_source.dart';
import 'round_picks.dart';
import 'share_text.dart';

/// Game over page (A12.4b, design 04): the total on flaps, ten score squares
/// with the share buttons and "Play again" on film; the five played photos as
/// cards below. Everything comes from `get_game_summary`.
class GameOverView extends ConsumerStatefulWidget {
  const GameOverView({
    super.key,
    required this.gameId,
    required this.onNotFinished,
  });

  final String gameId;

  /// The server says the game is not finished (a race): the host goes back to
  /// the round flow.
  final VoidCallback onNotFinished;

  @override
  ConsumerState<GameOverView> createState() => _GameOverViewState();
}

class _GameOverViewState extends ConsumerState<GameOverView> {
  static const int _maxTotal = 50000;

  final GlobalKey _cardKey = GlobalKey(debugLabel: 'share-card');
  bool _notFinishedHandled = false;
  bool _replaying = false;

  AppLocalizations get _l => AppLocalizations.of(context);
  String get _lang => Localizations.localeOf(context).languageCode;

  bool get _phone => isPhonePage(context);
  bool get _narrow =>
      MediaQuery.sizeOf(context).width < AppPageSizes.overNarrow;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(gameSummaryProvider(widget.gameId));
    final Widget body;
    if (async.hasValue) {
      body = _content(async.requireValue);
    } else if (async.hasError && !async.isLoading) {
      final error = GameError.fromException(async.error!);
      if (error is GameNotFinished) {
        // Race: the server has not completed the game. Back to the rounds.
        if (!_notFinishedHandled) {
          _notFinishedHandled = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) widget.onNotFinished();
          });
        }
        body = _loading();
      } else {
        body = FilmNotice(
          message: _l.messageFor(error),
          actionLabel: _l.guessRetry,
          onAction: () => ref.invalidate(gameSummaryProvider(widget.gameId)),
        );
      }
    } else {
      body = _loading();
    }
    // Keyboard focus starts at the top of the page, not on a button.
    return Focus(autofocus: true, child: body);
  }

  // ---- loading ------------------------------------------------------------

  Widget _loading() => FilmPage(
    current: FilmNav.none,
    holes: false,
    body: Semantics(
      container: true,
      label: _l.gameOverLoading,
      child: _page(
        summary: FlapBoard(
          text: '     ',
          semanticLabel: '',
          height: _totalHeight,
          expand: true,
          animate: false,
        ),
        share: _panel(const SizedBox(height: AppPageSizes.overAgainPhone)),
        actions: _panel(const SizedBox(height: AppPageSizes.overAgainPhone)),
        rounds: _phone
            ? Column(
                children: [
                  for (var i = 0; i < 3; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.s12),
                      child: SizedBox(
                        height: AppPageSizes.overPhotoPhone,
                        child: _skeleton(),
                      ),
                    ),
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < 5; i++) ...[
                    if (i > 0) const SizedBox(width: AppSpacing.s16),
                    Expanded(child: _skeleton()),
                  ],
                ],
              ),
      ),
    ),
  );

  Widget _skeleton() => ClipRRect(
    borderRadius: BorderRadius.circular(AppRadius.card),
    child: const SkeletonBox(),
  );

  // ---- page ---------------------------------------------------------------

  double get _totalHeight => _phone
      ? AppPageSizes.overTotalPhone
      : _narrow
      ? AppPageSizes.overTotalNarrow
      : AppPageSizes.overTotal;

  /// Dark summary over the film holes, the played photos below.
  Widget _page({
    required Widget summary,
    required Widget share,
    required Widget actions,
    required Widget rounds,
  }) {
    final phone = _phone;
    final gap = SizedBox(
      width: _narrow ? AppSpacing.s12 : AppSpacing.s20,
      height: AppSpacing.s14,
    );
    final top = phone
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [summary, gap, share, gap, actions],
          )
        : IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: _narrow
                      ? AppPageSizes.overSummaryNarrow
                      : AppPageSizes.overSummary,
                  child: summary,
                ),
                gap,
                Expanded(child: share),
                gap,
                SizedBox(
                  width: _narrow
                      ? AppPageSizes.overActionsNarrow
                      : AppPageSizes.overActions,
                  child: actions,
                ),
              ],
            ),
          );
    final below = PageFrame(
      top: AppSpacing.s18,
      bottom: phone ? AppSpacing.s18 : AppSpacing.s20,
      child: rounds,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ColoredBox(
          color: AppColors.film,
          child: FocusRingGround(
            child: PageFrame(
              top: AppSpacing.s4,
              bottom: AppSpacing.s12,
              child: top,
            ),
          ),
        ),
        const ColoredBox(color: AppColors.film, child: FilmHoles()),
        if (phone) below else Expanded(child: below),
      ],
    );
  }

  Widget _content(FinishedGame game) {
    final l = _l;
    final lang = _lang;
    return FilmPage(
      current: FilmNav.none,
      holes: false,
      body: _page(
        summary: _summary(l, lang, game),
        share: _sharePanel(l, lang, game),
        actions: _actions(l, game),
        rounds: Semantics(
          container: true,
          explicitChildNodes: true,
          label: l.gameOverFramesSemantic,
          child: RoundPhotoCards(
            columns: !_phone,
            sideBySide:
                MediaQuery.sizeOf(context).width >= AppPageSizes.overRowFrom,
            labels: RoundPhotoLabels(
              year: l.gameOverLabelYear,
              place: l.guessMobilePlaceLabel,
              story: l.gameOverStory,
              storySemantic: l.gameOverStorySemantic,
            ),
            rounds: [for (final r in game.rounds) _round(l, lang, r)],
          ),
        ),
      ),
    );
  }

  Widget _summary(AppLocalizations l, String lang, FinishedGame game) {
    final total = formatScore(game.totalScore, lang);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            l.gameOverTitle,
            style: AppPageText.display(40, color: AppColors.onDock),
          ),
        ),
        const SizedBox(height: AppSpacing.s8),
        FlapBoard(
          key: const ValueKey('game-over-total'),
          text: total,
          semanticLabel: l.gameOverSquareSemantic(total),
          height: _totalHeight,
          expand: true,
        ),
        const SizedBox(height: AppSpacing.s10),
        _sentence(l, lang, game.rounds),
      ],
    );
  }

  /// "50.000 üzerinden · En iyi karen Vapurlar, en zoru Eski cadde", the
  /// names in white.
  Widget _sentence(AppLocalizations l, String lang, List<FinishedRound> rs) {
    const mark = '\u0001';
    final max = formatScore(_maxTotal, lang);
    final picks = pickBestAndHardest([for (final r in rs) r.roundScore]);
    final names = [
      if (picks != null) _title(l, lang, rs[picks.bestIndex]),
      if (picks?.hardestIndex case final i?) _title(l, lang, rs[i]),
    ];
    final parts = switch (names.length) {
      0 => l.gameOverOutOf(max),
      1 => l.gameOverSummaryBest(max, mark),
      _ => l.gameOverSummaryBestHardest(max, mark, mark),
    }.split(mark);
    return Text.rich(
      key: const ValueKey('game-over-sentence'),
      TextSpan(
        children: [
          for (var i = 0; i < parts.length; i++) ...[
            TextSpan(text: parts[i]),
            if (i < names.length)
              TextSpan(
                text: names[i],
                style: const TextStyle(
                  color: AppColors.onDock,
                  fontWeight: FontWeight.w700,
                ),
              ),
          ],
        ],
      ),
      style: AppPageText.body(16, color: AppColors.roundDone),
    );
  }

  Widget _actions(AppLocalizations l, FinishedGame game) {
    final phone = _phone;
    final guest = ref.watch(authSnapshotProvider).value?.isAnonymous ?? false;
    final main = AppButton(
      label: game.isDaily ? l.dailyBackToDaily : l.gameOverPlayAgain,
      size: AppButtonSize.page,
      height: AppPageSizes.overAgainPhone,
      fontSize: phone ? 32 : 38,
      fullWidth: true,
      fill: !phone,
      onDarkDisabled: true,
      onPressed: game.isDaily
          ? () => context.go(AppRoutes.daily)
          : _replaying
          ? null
          : _replay,
    );
    final save = !guest
        ? null
        : AppButton(
            label: l.gameOverSaveScore,
            size: AppButtonSize.page,
            variant: AppButtonVariant.dock,
            height: phone
                ? AppPageSizes.overAgainPhone
                : AppPageSizes.buttonNavyHeight,
            fontSize: phone ? 20 : AppPageSizes.buttonNavyText,
            fullWidth: true,
            onPressed: () =>
                context.go(loginLocation(AppRoutes.game(widget.gameId))),
          );
    if (phone) {
      return Row(
        children: [
          Expanded(flex: 14, child: main),
          if (save != null) ...[
            const SizedBox(width: AppSpacing.s10),
            Expanded(flex: 10, child: save),
          ],
        ],
      );
    }
    return Column(
      children: [
        Expanded(child: main),
        if (save != null) ...[const SizedBox(height: AppSpacing.s10), save],
      ],
    );
  }

  // ---- rounds -------------------------------------------------------------

  /// The round's title without a trailing year that is shown anyway (A12.3).
  String _title(AppLocalizations l, String lang, FinishedRound r) {
    final title = r.titleFor(lang);
    if (title == null) return l.gameOverRoundN(r.roundNumber);
    return stripAnswerYear(title, r.yearMin, r.yearMax);
  }

  ImageProvider? _thumb(FinishedRound r) {
    try {
      final uri = ref
          .read(imageUrlBuilderProvider)
          .urlFor(r.storageKey, variant: ImageVariant.thumb);
      return ref.read(guessImageProviderProvider)(uri);
    } on Object {
      return null; // bad key or no base address: the skeleton stays
    }
  }

  RoundPhoto _round(AppLocalizations l, String lang, FinishedRound r) {
    final title = _title(l, lang, r);
    final years = formatYearRange(
      r.yearMin,
      r.yearMax,
      bcLabel: l.eraBc,
      adLabel: l.eraAd,
    );
    final named = titleEndsWithAnswerYear(title, r.yearMin, r.yearMax);
    final g = r.guess;
    final off = r.yearError?.round();
    final km = r.distanceKm;
    final said = g == null || off == null
        ? null
        : l.gameOverYouSaid(
            formatYear(g.year, bcLabel: l.eraBc, adLabel: l.eraAd),
            off == 0 ? l.gameOverSpotOn : l.gameOverYearsOff(off),
          );
    final lines = [
      said ?? l.gameOverNoGuess,
      if (g != null && km != null)
        l.guessDistanceAwayShort(formatScore(km.round(), lang)),
      if (r.hintPenalty > 0)
        l.guessResultHintPenaltyShort(formatScore(r.hintPenalty, lang)),
    ];
    final yearText = formatScore(r.yearScore, lang);
    final placeText = formatScore(r.locationScore, lang);
    final total = formatScore(r.roundScore, lang);
    final story = r.story;
    final location = r.locationLabelFor(lang);
    return RoundPhoto(
      image: _thumb(r),
      title: title,
      location: location,
      years: named ? null : years,
      lines: lines,
      scoreText: total,
      yearScore: r.yearScore,
      yearText: yearText,
      placeScore: r.locationScore,
      placeText: placeText,
      tag: r.isAi ? l.gameOverKindAi : null,
      semanticLabel: l.gameOverRowSemantic(
        r.roundNumber,
        location == null ? title : '$title, $location',
        years,
        '${lines.join('. ')}.',
        yearText,
        placeText,
        total,
      ),
      onStory: story == null
          ? null
          : () => showStoryDialog(
              context,
              labels: l.storyLabels,
              text: story.textFor(lang),
              onOpenSource: storySourceOpener(ref, story),
            ),
    );
  }

  // ---- share --------------------------------------------------------------

  DateTime _gameDate(FinishedGame game) {
    final daily = game.dailyDate == null
        ? null
        : DateTime.tryParse(game.dailyDate!);
    return daily ??
        game.finishedAt?.toLocal() ??
        ref.read(clockProvider)().toLocal();
  }

  String _modeLabel(AppLocalizations l, FinishedGame game) =>
      game.isDaily ? l.gameOverModeDaily : l.gameOverModeFree;

  Widget _panel(Widget child) => Container(
    padding: EdgeInsets.symmetric(
      horizontal: _phone || _narrow ? AppSpacing.s16 : AppSpacing.s20,
      vertical: _phone || _narrow ? AppSpacing.s16 : AppSpacing.s18,
    ),
    decoration: BoxDecoration(
      color: AppColors.dock,
      borderRadius: BorderRadius.circular(AppRadius.card),
    ),
    child: child,
  );

  Widget _sharePanel(AppLocalizations l, String lang, FinishedGame game) {
    final phone = _phone;
    final buttons = [
      (l.gameOverCopyText, () => _copy(game)),
      (l.gameOverDownloadShort, () => _preview(game)),
      (
        l.gameOverWhatsapp,
        () => _open(Uri.https('wa.me', '/', {'text': _shareText(game)})),
      ),
      (
        l.gameOverX,
        () => _open(
          Uri.https('x.com', '/intent/post', {'text': _shareText(game)}),
        ),
      ),
    ];
    Widget buttonRow(int from, int to) => Row(
      children: [
        for (var i = from; i < to; i++) ...[
          if (i > from) const SizedBox(width: AppSpacing.s8),
          Expanded(
            child: AppButton(
              label: buttons[i].$1,
              size: AppButtonSize.page,
              variant: AppButtonVariant.dock,
              height: AppPageSizes.overShare,
              dense: phone,
              fontSize: phone || _narrow ? 18 : 20,
              fullWidth: true,
              onPressed: buttons[i].$2,
            ),
          ),
        ],
      ],
    );
    return _panel(
      Column(
        mainAxisSize: phone ? MainAxisSize.min : MainAxisSize.max,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _squares(l.gameOverLabelYear, [
            for (final r in game.rounds) r.yearScore,
          ]),
          const SizedBox(height: AppSpacing.s6),
          _squares(l.guessMobilePlaceLabel, [
            for (final r in game.rounds) r.locationScore,
          ]),
          const SizedBox(height: AppSpacing.s12),
          if (!phone) const Spacer(),
          if (_narrow && !phone) ...[
            buttonRow(0, 2),
            const SizedBox(height: AppSpacing.s8),
            buttonRow(2, 4),
          ] else
            buttonRow(0, 4),
        ],
      ),
    );
  }

  /// One row of coloured score squares, as wide as the panel.
  Widget _squares(String label, List<int> scores) {
    final lang = _lang;
    return Semantics(
      container: true,
      label:
          '$label: '
          '${[for (final s in scores) formatScore(s, lang)].join(', ')}',
      excludeSemantics: true,
      child: Row(
        children: [
          SizedBox(
            width: AppPageSizes.overSquareLabel,
            child: Text(
              label,
              maxLines: 1,
              style: AppPageText.body(
                14,
                weight: FontWeight.w600,
                color: AppColors.onDock,
              ),
            ),
          ),
          for (final s in scores) ...[
            const SizedBox(width: AppSpacing.s6),
            Expanded(
              child: Container(
                key: const ValueKey('score-square'),
                height: _phone || _narrow
                    ? AppPageSizes.overSquarePhone
                    : AppPageSizes.overSquare,
                decoration: BoxDecoration(
                  color: AppColors.scoreLevelColor(s),
                  borderRadius: BorderRadius.circular(AppRadius.small),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// "İndir": the score card image first, downloaded from there.
  Future<void> _preview(FinishedGame game) {
    final l = _l;
    final lang = _lang;
    final dateText = l.gameOverDateLong(_gameDate(game));
    final totalText = formatScore(game.totalScore, lang);
    final card = ScoreCard(
      boundaryKey: _cardKey,
      labels: ScoreCardLabels(
        dateText: dateText,
        totalText: totalText,
        subtitle: l.gameOverCardSubtitle(
          formatScore(_maxTotal, lang),
          _modeLabel(l, game),
        ),
        yearLabel: l.gameOverLabelYear,
        locationLabel: l.gameOverLabelLocation,
        footer: l.gameOverCardFooter(ref.read(siteNameProvider)),
        semanticLabel: l.gameOverCardSemantic(dateText, totalText),
        squareSemantic: (s) => l.gameOverSquareSemantic(formatScore(s, lang)),
      ),
      yearScores: [for (final r in game.rounds) r.yearScore],
      locationScores: [for (final r in game.rounds) r.locationScore],
    );
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        key: const ValueKey('score-card-dialog'),
        backgroundColor: AppColors.surface,
        insetPadding: const EdgeInsets.all(AppSpacing.s18),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppPageSizes.overPreview),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.s18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    l.gameOverScoreCardTitle,
                    style: AppPageText.display(28),
                  ),
                ),
                const SizedBox(height: AppSpacing.s12),
                card,
                const SizedBox(height: AppSpacing.s12),
                Text(
                  l.gameOverShareNote,
                  style: AppPageText.body(15, color: AppColors.textSecondary),
                ),
                const SizedBox(height: AppSpacing.s16),
                AppButton(
                  label: l.gameOverDownload,
                  size: AppButtonSize.page,
                  height: AppPageSizes.buttonNavyHeight,
                  fontSize: 24,
                  fullWidth: true,
                  onPressed: () => _download(game),
                ),
                const SizedBox(height: AppSpacing.s8),
                AppButton(
                  label: l.storyLabels.close,
                  size: AppButtonSize.page,
                  variant: AppButtonVariant.outlined,
                  height: AppPageSizes.buttonOutlineHeight,
                  fontSize: AppPageSizes.buttonOutlineText,
                  fullWidth: true,
                  onPressed: () => Navigator.of(dialogContext).pop(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The text of the share buttons; holds no answer.
  String _shareText(FinishedGame game) {
    final l = _l;
    final lang = _lang;
    final date = _gameDate(game);
    return buildShareText(
      heading: game.isDaily
          ? l.gameOverShareHeadingDaily(l.gameOverDateShort(date))
          : l.gameOverShareHeadingFree,
      totalText: formatScore(game.totalScore, lang),
      maxText: formatScore(_maxTotal, lang),
      yearLabel: l.gameOverLabelYear,
      locationLabel: l.gameOverLabelLocation,
      yearScores: [for (final r in game.rounds) r.yearScore],
      locationScores: [for (final r in game.rounds) r.locationScore],
      siteName: ref.read(siteNameProvider),
    );
  }

  void _toast(String message) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _copy(FinishedGame game) async {
    final l = _l;
    try {
      await ref.read(shareActionsProvider).copyText(_shareText(game));
      if (mounted) _toast(l.gameOverCopied);
    } on Object {
      if (mounted) _toast(l.gameOverCopyFailed);
    }
  }

  Future<void> _open(Uri url) async {
    final l = _l;
    try {
      final ok = await ref.read(shareActionsProvider).openUrl(url);
      if (!ok && mounted) _toast(l.gameOverShareOpenFailed);
    } on Object {
      if (mounted) _toast(l.gameOverShareOpenFailed);
    }
  }

  Future<void> _download(FinishedGame game) async {
    final l = _l;
    final fileName =
        'pastpin-${DateFormat('yyyy-MM-dd').format(_gameDate(game))}.png';
    try {
      final boundary =
          _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) throw StateError('no card');
      final image = await boundary.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (data == null) throw StateError('no png');
      final ok = await ref
          .read(shareActionsProvider)
          .savePng(data.buffer.asUint8List(), fileName);
      if (!ok && mounted) _toast(l.gameOverDownloadFailed);
    } on Object {
      if (mounted) _toast(l.gameOverDownloadFailed);
    }
  }

  // ---- new game -----------------------------------------------------------

  /// A new free game with the remembered setup. When that is not possible
  /// (too few photos now, an era switched off, no network) the setup page
  /// opens instead, where the player sees why.
  Future<void> _replay() async {
    setState(() => _replaying = true);
    String target;
    try {
      final setup =
          await ref.read(playSetupStorageProvider).load() ?? PlaySetup.defaults;
      if (!mounted) return;
      final game = await ref
          .read(gameApiProvider)
          .createFreeGame(
            setup.toFilters(),
            roundTimeLimitSeconds: setup.time.seconds,
          );
      target = AppRoutes.game(game.gameId);
    } on Object {
      target = AppRoutes.play;
    }
    // Still busy: the page changes at once, so a second tap starts nothing.
    if (mounted) context.go(target);
  }
}
