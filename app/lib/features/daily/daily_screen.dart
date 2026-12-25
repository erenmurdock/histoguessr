import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_router.dart';
import '../../core/api/models/game_models.dart';
import '../../core/format/score_format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_page_theme.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/daily_frame.dart';
import '../../core/widgets/film_header.dart';
import '../../core/widgets/flap_number.dart';
import '../../core/widgets/focus_ring_ground.dart';
import '../../core/widgets/text_link.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/game_error_l10n.dart';
import '../game_over/game_over_providers.dart';
import '../game_over/share_text.dart';
import 'daily_controller.dart';
import 'daily_format.dart';

/// Daily game page (`/gunluk`, designs 02 / 03): the day's five frames on a
/// film strip. Not started: numbers and the start button; in progress: the
/// played frames with their scores; completed: total, scores, share. Only
/// `get_daily_status` feeds it, no photo is requested or shown.
class DailyScreen extends ConsumerStatefulWidget {
  const DailyScreen({super.key});

  /// Highest score of the daily (5 x 10.000).
  static const int maxScore = 50000;
  static const int frames = 5;

  @override
  ConsumerState<DailyScreen> createState() => _DailyScreenState();
}

class _DailyScreenState extends ConsumerState<DailyScreen> {
  AppLocalizations get _l => AppLocalizations.of(context);
  String get _lang => Localizations.localeOf(context).languageCode;
  DailyController get _ctrl => ref.read(dailyControllerProvider.notifier);

  bool get _phone => isPhonePage(context);
  bool get _low =>
      _phone &&
      MediaQuery.sizeOf(context).height < AppPageSizes.dailyLowBelowHeight;
  bool get _narrow =>
      MediaQuery.sizeOf(context).width < AppPageSizes.dailyNarrow;

  /// Start / Continue / See the answers: all need the game id.
  Future<void> _openGame() async {
    final id = await _ctrl.openGame();
    if (id != null && mounted) context.go(AppRoutes.game(id));
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(dailyControllerProvider);
    final l = _l;
    final phone = _phone;
    final completed = s.phase == DailyPhase.completed;
    final rows = phone && completed;
    final strip = PageFrame(child: rows ? _rows(l, s) : _strip(l, s));
    return FilmPage(
      current: FilmNav.daily,
      holes: false,
      color: AppColors.film,
      body: FocusRingGround(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _date(l, s),
            if (rows)
              PageFrame(bottom: AppSpacing.s8, child: _total(l, s.status!)),
            const FilmHoles(),
            if (phone && !rows) strip else Expanded(child: strip),
            const FilmHoles(),
            if (phone && !rows) Expanded(child: _lower(l, s)) else _lower(l, s),
          ],
        ),
      ),
      bottom: s.status == null ? null : _countdown(l, s),
    );
  }

  Widget _date(AppLocalizations l, DailyViewState s) {
    final status = s.status;
    final date = status == null ? null : DateTime.tryParse(status.dailyDate);
    return PageFrame(
      top: AppSpacing.s4,
      bottom: AppSpacing.s8,
      child: Text(
        // The line keeps its height while the date is not known yet.
        date == null ? ' ' : l.dailyDateLine(date),
        style: AppPageText.display(
          _phone ? 22 : 26,
          color: AppColors.roundDone,
        ),
      ),
    );
  }

  // ---- the strip -----------------------------------------------------------------

  Widget _frame(
    AppLocalizations l,
    DailyViewState s,
    int n,
    DailyFrameStyle style,
  ) {
    final rounds = s.status?.rounds ?? const <DailyRoundResult>[];
    final r = s.phase != DailyPhase.loading && n <= rounds.length
        ? rounds[n - 1]
        : null;
    final lang = _lang;
    return DailyFrame(
      number: n,
      title: l.dailyFrame(n),
      tight: _narrow,
      style: style,
      semanticLabel: r == null
          ? l.dailySlotSemantic(n)
          : '${l.dailySlotDoneSemantic(n)}: '
                '${formatScore(r.roundScore, lang)}. '
                '${l.gameOverLabelYear} ${formatScore(r.yearScore, lang)}, '
                '${l.guessMobilePlaceLabel} '
                '${formatScore(r.locationScore, lang)}',
      score: r == null
          ? null
          : DailyFrameScore(
              scoreText: formatScore(r.roundScore, lang),
              yearScore: r.yearScore,
              yearText: formatScore(r.yearScore, lang),
              yearLabel: l.gameOverLabelYear,
              placeScore: r.locationScore,
              placeText: formatScore(r.locationScore, lang),
              placeLabel: l.guessMobilePlaceLabel,
            ),
    );
  }

  int _count(DailyViewState s) => s.status?.roundCount ?? DailyScreen.frames;

  Widget _strip(AppLocalizations l, DailyViewState s) {
    final phone = _phone;
    final height = !phone
        ? null
        : _low
        ? AppPageSizes.dailyFrameLow
        : AppPageSizes.dailyFramePhone;
    return Semantics(
      container: s.phase == DailyPhase.loading,
      label: s.phase == DailyPhase.loading ? l.dailyLoading : null,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: height ?? AppPageSizes.dailyStripMin,
        ),
        child: SizedBox(
          height: height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var n = 1; n <= _count(s); n++) ...[
                if (n > 1)
                  SizedBox(
                    width: phone
                        ? AppPageSizes.dailyFrameGapPhone
                        : AppPageSizes.dailyFrameGap,
                  ),
                Expanded(
                  child: _frame(
                    l,
                    s,
                    n,
                    phone ? DailyFrameStyle.small : DailyFrameStyle.tall,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Phone, completed: one row per frame, sharing the height.
  Widget _rows(AppLocalizations l, DailyViewState s) => Column(
    children: [
      for (var n = 1; n <= _count(s); n++) ...[
        if (n > 1) const SizedBox(height: AppPageSizes.dailyFrameGapPhone),
        Expanded(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: _low
                  ? AppPageSizes.dailyRowMinLow
                  : AppPageSizes.dailyRowMin,
            ),
            child: _frame(l, s, n, DailyFrameStyle.row),
          ),
        ),
      ],
    ],
  );

  // ---- under the strip ------------------------------------------------------------

  Widget _lower(AppLocalizations l, DailyViewState s) {
    final phone = _phone;
    return PageFrame(
      top: _low ? AppSpacing.s8 : AppSpacing.s18,
      bottom: _low
          ? AppSpacing.s12
          : phone
          ? AppSpacing.s16
          : AppSpacing.s24,
      child: switch (s.phase) {
        DailyPhase.loading => _heading(l, l.dailySubtitle),
        DailyPhase.failed => _failed(l, s),
        DailyPhase.notStarted || DailyPhase.inProgress => _play(l, s),
        DailyPhase.completed => _completed(l, s),
      },
    );
  }

  Widget _heading(AppLocalizations l, String text) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        header: true,
        child: Text(
          l.dailyTitle,
          style: AppPageText.display(
            _low
                ? 40
                : _phone || _narrow
                ? 46
                : 58,
            color: AppColors.onDock,
            height: 1,
          ),
        ),
      ),
      const SizedBox(height: AppSpacing.s6),
      Text(text, style: AppPageText.body(18, color: AppColors.roundDone)),
    ],
  );

  Widget _failed(AppLocalizations l, DailyViewState s) {
    final heading = _heading(l, l.messageFor(s.error!));
    final retry = AppButton(
      label: l.dailyRetry,
      size: AppButtonSize.page,
      fullWidth: true,
      onPressed: _ctrl.reload,
    );
    if (_phone) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          heading,
          const SizedBox(height: AppSpacing.s16),
          retry,
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: heading),
        const SizedBox(width: AppSpacing.s24),
        SizedBox(width: AppPageSizes.dailyStartWidth, child: retry),
      ],
    );
  }

  Widget _play(AppLocalizations l, DailyViewState s) {
    final phone = _phone;
    final status = s.status!;
    final inProgress = s.phase == DailyPhase.inProgress;
    final heading = _heading(
      l,
      inProgress
          ? l.dailyProgress(status.rounds.length, status.roundCount)
          : l.dailySubtitle,
    );
    final facts = [
      (
        l.dailyTileRoundsTitle,
        l.dailyTileRoundsBody(formatScore(DailyScreen.maxScore, _lang)),
      ),
      (l.dailyTileTimeTitle, l.dailyTileTimeBody),
      (l.dailyTileHintsTitle, l.dailyTileHintsBody),
    ];
    final start = AppButton(
      label: inProgress ? l.dailyContinue : l.dailyStart,
      size: AppButtonSize.page,
      height: _low
          ? AppPageSizes.dailyStartHeightLow
          : phone
          ? AppPageSizes.dailyStartHeightPhone
          : AppPageSizes.dailyStartHeight,
      fontSize: phone ? 36 : 40,
      fullWidth: true,
      onDarkDisabled: true,
      onPressed: s.busy ? null : _openGame,
    );
    if (phone) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          heading,
          SizedBox(height: _low ? AppSpacing.s10 : AppSpacing.s16),
          for (final f in facts) ...[
            Expanded(child: _fact(f.$1, f.$2, row: true)),
            SizedBox(height: _low ? AppSpacing.s6 : AppSpacing.s8),
          ],
          SizedBox(height: _low ? AppSpacing.s4 : AppSpacing.s8),
          ..._error(l, s),
          start,
        ],
      );
    }
    final gap = SizedBox(width: _narrow ? AppSpacing.s20 : 44);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ..._error(l, s),
        Row(
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: _narrow ? 230 : 380),
              child: heading,
            ),
            gap,
            Expanded(
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < facts.length; i++) ...[
                      if (i > 0)
                        SizedBox(
                          width: _narrow ? AppSpacing.s10 : AppSpacing.s16,
                        ),
                      Expanded(child: _fact(facts[i].$1, facts[i].$2)),
                    ],
                  ],
                ),
              ),
            ),
            gap,
            SizedBox(
              width: _narrow
                  ? AppPageSizes.dailyActionsWidthNarrow
                  : AppPageSizes.dailyStartWidth,
              child: start,
            ),
          ],
        ),
      ],
    );
  }

  /// One fact about the daily game. [row]: phone, the two texts side by side.
  Widget _fact(String title, String body, {bool row = false}) {
    final head = Text(
      title,
      maxLines: 1,
      style: AppPageText.display(
        row ? 27 : 28,
        color: AppColors.onDock,
        height: 1,
      ),
    );
    final text = Text(
      body,
      style: AppPageText.body(
        16,
        weight: FontWeight.w600,
        color: AppColors.roundDone,
        height: 1.25,
      ),
    );
    return MergeSemantics(
      child: Container(
        constraints: BoxConstraints(
          minHeight: _low
              ? AppPageSizes.dailyTileMinLow
              : AppPageSizes.dailyTileMin,
        ),
        padding: EdgeInsets.symmetric(
          horizontal: row || !_narrow ? AppSpacing.s16 : AppSpacing.s10,
          vertical: row ? AppSpacing.s4 : AppSpacing.s14,
        ),
        decoration: BoxDecoration(
          color: AppColors.dock,
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: row
            ? Row(
                children: [
                  head,
                  const SizedBox(width: AppSpacing.s12),
                  Expanded(
                    child: Align(alignment: Alignment.centerRight, child: text),
                  ),
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(fit: BoxFit.scaleDown, child: head),
                  const SizedBox(height: AppSpacing.s4),
                  text,
                ],
              ),
      ),
    );
  }

  /// Why the last start failed.
  List<Widget> _error(AppLocalizations l, DailyViewState s) => [
    if (s.actionError != null) ...[
      Semantics(
        liveRegion: true,
        child: Text(
          l.messageFor(s.actionError!),
          style: AppPageText.body(
            16,
            weight: FontWeight.w600,
            color: AppColors.accent,
          ),
        ),
      ),
      const SizedBox(height: AppSpacing.s12),
    ],
  ];

  // ---- completed ---------------------------------------------------------------

  Widget _total(AppLocalizations l, DailyStatus status) {
    final total = formatScore(status.totalScore, _lang);
    return Semantics(
      container: true,
      label: '${l.dailyYourScore}: $total',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!_phone) ...[
            Text(
              l.dailyYourScore,
              style: AppPageText.body(16, color: AppColors.roundDone),
            ),
            const SizedBox(height: AppSpacing.s8),
          ],
          FlapBoard(
            key: const ValueKey('daily-total'),
            text: total,
            semanticLabel: '',
            height: _low
                ? AppPageSizes.dailyTotalLow
                : _phone
                ? AppPageSizes.dailyTotalPhone
                : AppPageSizes.dailyTotal,
            expand: true,
          ),
        ],
      ),
    );
  }

  Widget _completed(AppLocalizations l, DailyViewState s) {
    final status = s.status!;
    final phone = _phone;
    final phoneAction = _low
        ? AppPageSizes.dailyActionLow
        : AppPageSizes.dailyActionPhone;
    final share = AppButton(
      label: l.dailyShare,
      size: AppButtonSize.page,
      height: phone ? phoneAction : AppPageSizes.buttonHeight,
      fontSize: phone || _narrow ? 26 : AppPageSizes.buttonText,
      fullWidth: true,
      onPressed: () => _share(status),
    );
    final answers = AppButton(
      label: l.dailyViewAnswers,
      size: AppButtonSize.page,
      variant: AppButtonVariant.dock,
      height: phone ? phoneAction : AppPageSizes.buttonNavyHeight,
      fontSize: phone ? 20 : AppPageSizes.buttonNavyText,
      fullWidth: true,
      onDarkDisabled: true,
      onPressed: s.busy ? null : _openGame,
    );
    if (phone) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ..._error(l, s),
          Row(
            children: [
              Expanded(flex: 14, child: share),
              const SizedBox(width: AppSpacing.s10),
              Expanded(flex: 10, child: answers),
            ],
          ),
        ],
      );
    }
    final best = _best(status);
    final gap = SizedBox(width: _narrow ? AppSpacing.s24 : 44);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ..._error(l, s),
        Row(
          children: [
            SizedBox(
              width: _narrow
                  ? AppPageSizes.dailyTotalWidthNarrow
                  : AppPageSizes.dailyTotalWidth,
              child: _total(l, status),
            ),
            gap,
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      l.dailyDoneTitle,
                      style: AppPageText.display(
                        _narrow ? 32 : 40,
                        color: AppColors.onDock,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s6),
                  Text(
                    [
                      if (best != null)
                        l.dailyBestFrame(best.$1, formatScore(best.$2, _lang)),
                      l.dailyTomorrow,
                    ].join(' '),
                    style: AppPageText.body(18, color: AppColors.roundDone),
                  ),
                ],
              ),
            ),
            gap,
            SizedBox(
              width: _narrow
                  ? AppPageSizes.dailyActionsWidthNarrow
                  : AppPageSizes.dailyActionsWidth,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  share,
                  const SizedBox(height: AppSpacing.s10),
                  answers,
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// (number, score) of the best frame; null when nothing scored.
  (int, int)? _best(DailyStatus status) {
    (int, int)? best;
    for (var i = 0; i < status.rounds.length; i++) {
      final score = status.rounds[i].roundScore;
      if (score > (best?.$2 ?? 0)) best = (i + 1, score);
    }
    return best;
  }

  // ---- countdown bar ------------------------------------------------------------

  Widget _countdown(AppLocalizations l, DailyViewState s) {
    final phone = _phone;
    final completed = s.phase == DailyPhase.completed;
    final time = formatCountdown(Duration(seconds: s.remainingSeconds));
    final label = completed ? l.dailyNextIn : l.dailyTodayLeft;
    final pad = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: AppColors.dock,
      child: FocusRingGround(
        child: PageFrame(
          bottom: pad.bottom,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: phone
                  ? AppPageSizes.dailyBarPhone
                  : AppPageSizes.dailyBar,
            ),
            child: Row(
              children: [
                // One label, no live region: a counter read out every
                // second would drown the screen reader.
                Expanded(
                  child: Semantics(
                    container: true,
                    label: '$label: ${l.dailyCountdownSemantic(time)}',
                    excludeSemantics: true,
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            label,
                            style: AppPageText.body(
                              phone ? 14.5 : 18,
                              weight: FontWeight.w600,
                              color: AppColors.onDock,
                              height: 1.2,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: phone ? AppSpacing.s10 : AppSpacing.s18,
                        ),
                        FlapBoard(
                          key: const ValueKey('daily-countdown'),
                          text: time,
                          semanticLabel: '',
                          height: phone
                              ? AppPageSizes.dailyCountdownPhone
                              : AppPageSizes.dailyCountdown,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.s12),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: phone
                        ? AppPageSizes.dailyLinkPhone
                        : double.infinity,
                  ),
                  child: TextLink(
                    label: completed && !phone
                        ? l.dailyWhileWaiting
                        : l.dailyPlayFree,
                    onDark: true,
                    fontSize: phone ? 14.5 : 18,
                    onTap: () => context.go(AppRoutes.play),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---- share -------------------------------------------------------------------

  void _toast(String message) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message)));
  }

  /// Copies the result text (date and squares; no answers).
  Future<void> _share(DailyStatus status) async {
    final l = _l;
    final date = DateTime.tryParse(status.dailyDate) ?? DateTime.now();
    final text = buildShareText(
      heading: l.gameOverShareHeadingDaily(l.gameOverDateShort(date)),
      totalText: formatScore(status.totalScore, _lang),
      maxText: formatScore(DailyScreen.maxScore, _lang),
      yearLabel: l.gameOverLabelYear,
      locationLabel: l.gameOverLabelLocation,
      yearScores: [for (final r in status.rounds) r.yearScore],
      locationScores: [for (final r in status.rounds) r.locationScore],
      siteName: ref.read(siteNameProvider),
    );
    try {
      await ref.read(shareActionsProvider).copyText(text);
      if (mounted) _toast(l.gameOverCopied);
    } on Object {
      if (mounted) _toast(l.gameOverCopyFailed);
    }
  }
}
