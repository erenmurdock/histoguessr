import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/app_router.dart';
import '../../core/api/game_error.dart';
import '../../core/api/models/summary_models.dart';
import '../../core/format/score_format.dart';
import '../../core/auth/return_path.dart';
import '../../core/providers.dart';
import '../../core/storage/image_variant.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_sizes.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/game_summary_card.dart';
import '../../core/widgets/rounds_table.dart';
import '../../core/widgets/score_card.dart';
import '../../core/widgets/share_buttons.dart';
import '../../core/widgets/skeleton_box.dart';
import '../../core/widgets/story_card.dart';
import '../../core/year/answer_title.dart';
import '../../core/year/year_scale.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/game_error_l10n.dart';
import '../../l10n/story_labels_l10n.dart';
import '../guess/guess_providers.dart';
import 'game_over_providers.dart';
import 'open_story_source.dart';
import 'round_picks.dart';
import 'share_text.dart';

/// Game Over screen body (A5.5): summary, rounds table, "Play free play" and
/// the shareable score card. Everything comes from `get_game_summary`; the page
/// header and scroll area belong to the guess screen that hosts it.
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
  static const double _skeletonSummaryHeight = 116;
  static const double _skeletonTableHeight = 420;

  final GlobalKey _cardKey = GlobalKey(debugLabel: 'share-card');
  bool _notFinishedHandled = false;

  AppLocalizations get _l => AppLocalizations.of(context);
  String get _lang => Localizations.localeOf(context).languageCode;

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
        body = _failed(error);
      }
    } else {
      body = _loading();
    }
    // Keyboard focus starts at the top of the page, not on a button.
    return Focus(autofocus: true, child: body);
  }

  // ---- loading / error ----------------------------------------------------

  Widget _loading() {
    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _skeleton(_skeletonSummaryHeight),
        const SizedBox(height: AppSpacing.s24),
        _skeleton(_skeletonTableHeight),
      ],
    );
    return Semantics(
      container: true,
      label: _l.gameOverLoading,
      child: _twoColumns(
        left: left,
        right: _skeleton(AppSizes.guessSidebarWidth),
      ),
    );
  }

  Widget _skeleton(double height) => ClipRRect(
    borderRadius: BorderRadius.circular(AppRadius.card),
    child: SizedBox(height: height, child: const SkeletonBox()),
  );

  Widget _failed(GameError error) {
    final l = _l;
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 480),
        padding: const EdgeInsets.all(AppSpacing.s28),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(
            width: AppSizes.borderWidth,
            color: AppColors.border,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l.messageFor(error),
              style: AppTextStyles.body.copyWith(color: AppColors.danger),
            ),
            const SizedBox(height: AppSpacing.s16),
            AppButton(
              label: l.guessRetry,
              variant: AppButtonVariant.secondary,
              leadingIcon: LucideIcons.refreshCw,
              onPressed: () =>
                  ref.invalidate(gameSummaryProvider(widget.gameId)),
            ),
          ],
        ),
      ),
    );
  }

  // ---- content ------------------------------------------------------------

  Widget _twoColumns({required Widget left, required Widget right}) {
    final wide =
        MediaQuery.sizeOf(context).width >= AppSizes.guessStackBreakpoint;
    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          left,
          const SizedBox(height: AppSpacing.s24),
          right,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: left),
        const SizedBox(width: AppSpacing.s24),
        SizedBox(width: AppSizes.guessSidebarWidth, child: right),
      ],
    );
  }

  Widget _content(FinishedGame game) {
    final l = _l;
    final lang = _lang;
    final rounds = game.rounds;
    final sentence = _sentence(l, lang, rounds);
    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GameSummaryCard(
          title: l.gameOverTitle,
          sentence: sentence,
          totalText: formatScore(game.totalScore, lang),
          maxText: l.gameOverOutOf(formatScore(_maxTotal, lang)),
        ),
        const SizedBox(height: AppSpacing.s24),
        RoundsTable(labels: _tableLabels(l), rows: _rows(l, lang, rounds)),
        const SizedBox(height: AppSpacing.s24),
        Align(
          alignment: Alignment.centerLeft,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              AppButton(
                label: l.gameOverPlayFree,
                size: AppButtonSize.large,
                leadingIcon: LucideIcons.play,
                onPressed: _playFree,
              ),
              if (ref.watch(authSnapshotProvider).value?.isAnonymous ?? false)
                AppButton(
                  label: l.authSavePrompt,
                  size: AppButtonSize.large,
                  variant: AppButtonVariant.text,
                  leadingIcon: LucideIcons.logIn,
                  onPressed: () =>
                      context.go(loginLocation(AppRoutes.game(widget.gameId))),
                ),
              if (game.isDaily)
                AppButton(
                  label: l.dailyBackToDaily,
                  size: AppButtonSize.large,
                  variant: AppButtonVariant.text,
                  onPressed: () => context.go(AppRoutes.daily),
                ),
            ],
          ),
        ),
      ],
    );
    return _twoColumns(left: left, right: _sharePanel(l, lang, game));
  }

  String? _sentence(AppLocalizations l, String lang, List<FinishedRound> rs) {
    final picks = pickBestAndHardest([for (final r in rs) r.roundScore]);
    if (picks == null) return null;
    String name(int i) => _title(l, lang, rs[i]);
    final best = name(picks.bestIndex);
    final hardest = picks.hardestIndex;
    return hardest == null
        ? l.gameOverSummaryBest(best)
        : l.gameOverSummaryBestHardest(best, name(hardest));
  }

  RoundsTableLabels _tableLabels(AppLocalizations l) => RoundsTableLabels(
    title: l.gameOverRoundsTitle,
    photo: l.gameOverColPhoto,
    answer: l.gameOverColAnswer,
    guess: l.gameOverColGuess,
    year: l.gameOverColYear,
    location: l.gameOverColLocation,
    total: l.gameOverColTotal,
    storyShow: l.gameOverStoryShow,
    storyHide: l.gameOverStoryHide,
  );

  String _year(AppLocalizations l, int year) =>
      formatYear(year, bcLabel: l.eraBc, adLabel: l.eraAd);

  /// The round's title without a trailing year the table shows anyway
  /// (A12.3).
  String _title(AppLocalizations l, String lang, FinishedRound r) {
    final title = r.titleFor(lang);
    if (title == null) return l.gameOverRoundN(r.roundNumber);
    return stripAnswerYear(title, r.yearMin, r.yearMax);
  }

  String _answerYears(AppLocalizations l, FinishedRound r) =>
      formatYearRange(r.yearMin, r.yearMax, bcLabel: l.eraBc, adLabel: l.eraAd);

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

  List<RoundsTableRow> _rows(
    AppLocalizations l,
    String lang,
    List<FinishedRound> rounds,
  ) {
    return [
      for (final r in rounds)
        () {
          final title = _title(l, lang, r);
          final answerYears = _answerYears(l, r);
          final g = r.guess;
          final years = r.yearError?.round();
          final km = r.distanceKm;
          final detail = g == null || years == null || km == null
              ? null
              : '${l.gameOverYearsOff(years)} · '
                    '${l.gameOverKm(formatScore(km.round(), lang))}';
          final guessMain = g == null ? l.gameOverNoGuess : _year(l, g.year);
          final guessSemantic = g == null || detail == null
              ? l.gameOverNoGuess
              : l.gameOverGuessSemantic(_year(l, g.year), detail);
          final total = formatScore(r.roundScore, lang);
          return RoundsTableRow(
            thumb: _thumb(r),
            answerTitle: title,
            answerYears: answerYears,
            kindLabel: r.isAi ? l.gameOverKindAi : l.gameOverKindReal,
            guessMain: guessMain,
            guessDetail: detail,
            yearScore: formatScore(r.yearScore, lang),
            locationScore: formatScore(r.locationScore, lang),
            total: total,
            penalty: r.hintPenalty > 0
                ? '−${formatScore(r.hintPenalty, lang)}'
                : null,
            story: r.story == null
                ? null
                : StoryCard(
                    labels: l.storyLabels,
                    text: r.story!.textFor(lang),
                    fullText: true,
                    onOpenSource: storySourceOpener(ref, r.story),
                  ),
            semanticLabel: l.gameOverRowSemantic(
              r.roundNumber,
              title,
              answerYears,
              guessSemantic,
              formatScore(r.yearScore, lang),
              formatScore(r.locationScore, lang),
              total,
            ),
          );
        }(),
    ];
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

  Widget _sharePanel(AppLocalizations l, String lang, FinishedGame game) {
    final site = ref.read(siteNameProvider);
    final date = _gameDate(game);
    final dateText = l.gameOverDateLong(date);
    final totalText = formatScore(game.totalScore, lang);
    final labels = ScoreCardLabels(
      dateText: dateText,
      totalText: totalText,
      subtitle: l.gameOverCardSubtitle(
        formatScore(_maxTotal, lang),
        _modeLabel(l, game),
      ),
      yearLabel: l.gameOverLabelYear,
      locationLabel: l.gameOverLabelLocation,
      footer: l.gameOverCardFooter(site),
      semanticLabel: l.gameOverCardSemantic(dateText, totalText),
      squareSemantic: (s) => l.gameOverSquareSemantic(formatScore(s, lang)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(l.gameOverScoreCardTitle, style: AppTextStyles.title2),
        ),
        const SizedBox(height: AppSpacing.s14),
        ScoreCard(
          boundaryKey: _cardKey,
          labels: labels,
          yearScores: [for (final r in game.rounds) r.yearScore],
          locationScores: [for (final r in game.rounds) r.locationScore],
        ),
        const SizedBox(height: AppSpacing.s16),
        ShareButtons(
          actions: [
            ShareAction(
              label: l.gameOverCopyText,
              icon: LucideIcons.copy,
              onPressed: () => _copy(game),
            ),
            ShareAction(
              label: l.gameOverDownload,
              icon: LucideIcons.download,
              onPressed: () => _download(game),
            ),
            ShareAction(
              label: l.gameOverWhatsapp,
              icon: LucideIcons.messageCircle,
              onPressed: () =>
                  _open(Uri.https('wa.me', '/', {'text': _shareText(game)})),
            ),
            ShareAction(
              label: l.gameOverX,
              icon: LucideIcons.share2,
              onPressed: () => _open(
                Uri.https('x.com', '/intent/post', {'text': _shareText(game)}),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.s12),
        Text(
          l.gameOverShareNote,
          style: AppTextStyles.bodySmall.copyWith(color: AppColors.textMuted),
        ),
      ],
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

  /// "Play free" opens the setup screen (A6.1); no game is created here.
  void _playFree() => context.go(AppRoutes.play);
}
