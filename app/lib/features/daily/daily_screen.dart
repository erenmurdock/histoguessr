import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/app_router.dart';
import '../../core/api/models/game_models.dart';
import '../../core/format/score_format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_sizes.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/auth_header_action.dart';
import '../../core/widgets/brand_logo.dart';
import '../../core/widgets/daily_slot_row.dart';
import '../../core/widgets/info_tile.dart';
import '../../core/widgets/nav_link.dart';
import '../../core/widgets/score_square.dart';
import '../../core/widgets/skeleton_box.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/game_error_l10n.dart';
import '../game_over/game_over_providers.dart';
import '../game_over/share_text.dart';
import 'daily_controller.dart';
import 'daily_format.dart';

/// Daily Challenge page (`/gunluk`): not started, in progress, completed.
class DailyScreen extends ConsumerStatefulWidget {
  const DailyScreen({super.key});

  /// Highest score of the daily (5 x 10.000).
  static const int maxScore = 50000;
  static const double contentMaxWidth = 880;

  @override
  ConsumerState<DailyScreen> createState() => _DailyScreenState();
}

class _DailyScreenState extends ConsumerState<DailyScreen> {
  AppLocalizations get _l => AppLocalizations.of(context);
  String get _lang => Localizations.localeOf(context).languageCode;
  DailyController get _ctrl => ref.read(dailyControllerProvider.notifier);

  bool get _tight => MediaQuery.sizeOf(context).height < 860;

  /// Start / Continue / See the answers: all need the game id.
  Future<void> _openGame() async {
    final id = await _ctrl.openGame();
    if (id != null && mounted) context.go(AppRoutes.game(id));
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(dailyControllerProvider);
    final l = _l;
    final side =
        AppSizes.screenSizeForWidth(MediaQuery.sizeOf(context).width) ==
            ScreenSize.compact
        ? AppSizes.pagePaddingMobile
        : AppSizes.pagePaddingDesktop;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppHeader(
            leading: BrandLogo(onTap: () => context.go(AppRoutes.daily)),
            trailing: [
              NavLink(
                label: l.playNavPlay,
                onTap: () => context.go(AppRoutes.play),
              ),
              NavLink(label: l.playNavDaily, active: true, onTap: () {}),
              const AuthHeaderAction(),
            ],
          ),
          Expanded(
            child: SingleChildScrollView(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: DailyScreen.contentMaxWidth + 2 * side,
                  ),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      side,
                      _tight ? AppSpacing.s32 : AppSpacing.s48,
                      side,
                      AppSpacing.s32,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _heading(l, s),
                        const SizedBox(height: AppSpacing.s28),
                        _card(l, s),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---- heading -----------------------------------------------------------------

  Widget _heading(AppLocalizations l, DailyViewState s) {
    final date = s.status == null
        ? null
        : DateTime.tryParse(s.status!.dailyDate);
    return Column(
      children: [
        if (date != null) ...[
          Text(
            l.dailyDateLine(date),
            textAlign: TextAlign.center,
            style: AppTextStyles.label.copyWith(color: AppColors.accentText),
          ),
          const SizedBox(height: AppSpacing.s8),
        ],
        Semantics(
          header: true,
          child: Text(
            l.dailyTitle,
            textAlign: TextAlign.center,
            style: AppTextStyles.headline1,
          ),
        ),
        const SizedBox(height: AppSpacing.s8),
        Text(
          l.dailySubtitle,
          textAlign: TextAlign.center,
          style: AppTextStyles.body.copyWith(
            fontSize: 18,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }

  // ---- card --------------------------------------------------------------------

  Widget _card(AppLocalizations l, DailyViewState s) {
    return AppCard(
      radius: AppRadius.card,
      padding: const EdgeInsets.all(AppSpacing.s28),
      child: switch (s.phase) {
        DailyPhase.loading => _loading(l),
        DailyPhase.failed => _failed(l, s),
        DailyPhase.notStarted || DailyPhase.inProgress => _play(l, s),
        DailyPhase.completed => _completed(l, s),
      },
    );
  }

  Widget _loading(AppLocalizations l) {
    return Semantics(
      label: l.dailyLoading,
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 150,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.card),
              child: const SkeletonBox(),
            ),
          ),
          const SizedBox(height: AppSpacing.s20),
          SizedBox(
            height: 70,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.card),
              child: const SkeletonBox(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _failed(AppLocalizations l, DailyViewState s) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          l.messageFor(s.error!),
          textAlign: TextAlign.center,
          style: AppTextStyles.body.copyWith(color: AppColors.danger),
        ),
        const SizedBox(height: AppSpacing.s16),
        AppButton(
          label: l.dailyRetry,
          variant: AppButtonVariant.tonal,
          onPressed: _ctrl.reload,
        ),
      ],
    );
  }

  // ---- not started / in progress -------------------------------------------------

  Widget _play(AppLocalizations l, DailyViewState s) {
    final status = s.status!;
    final inProgress = s.phase == DailyPhase.inProgress;
    final done = inProgress ? status.rounds.length : 0;
    final tiles = [
      InfoTile(
        title: l.dailyTileRoundsTitle,
        body: l.dailyTileRoundsBody(formatScore(DailyScreen.maxScore, _lang)),
      ),
      InfoTile(title: l.dailyTileTimeTitle, body: l.dailyTileTimeBody),
      InfoTile(title: l.dailyTileHintsTitle, body: l.dailyTileHintsBody),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DailySlotRow(
          count: status.roundCount,
          done: done,
          slotLabel: l.dailySlotSemantic,
          doneLabel: l.dailySlotDoneSemantic,
        ),
        const SizedBox(height: AppSpacing.s20),
        if (inProgress) ...[
          Text(
            l.dailyProgress(done, status.roundCount),
            textAlign: TextAlign.center,
            style: AppTextStyles.label.copyWith(color: AppColors.accentText),
          ),
          const SizedBox(height: AppSpacing.s16),
        ],
        LayoutBuilder(
          builder: (context, c) {
            if (c.maxWidth < 640) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < tiles.length; i++) ...[
                    if (i > 0) const SizedBox(height: AppSpacing.s12),
                    tiles[i],
                  ],
                ],
              );
            }
            // Equal-height tiles in a row (stretch needs a bounded height).
            return IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < tiles.length; i++) ...[
                    if (i > 0) const SizedBox(width: AppSpacing.s12),
                    Expanded(child: tiles[i]),
                  ],
                ],
              ),
            );
          },
        ),
        const SizedBox(height: AppSpacing.s24),
        Center(
          child: AppButton(
            label: inProgress ? l.dailyContinue : l.dailyStart,
            size: AppButtonSize.xlarge,
            trailingIcon: LucideIcons.arrowRight,
            onPressed: s.busy ? null : _openGame,
          ),
        ),
        _actionError(l, s),
      ],
    );
  }

  Widget _actionError(AppLocalizations l, DailyViewState s) {
    if (s.actionError == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.s12),
      child: Text(
        l.messageFor(s.actionError!),
        textAlign: TextAlign.center,
        style: AppTextStyles.bodySmall.copyWith(color: AppColors.danger),
      ),
    );
  }

  // ---- completed ---------------------------------------------------------------

  Widget _completed(AppLocalizations l, DailyViewState s) {
    final status = s.status!;
    final lang = _lang;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l.dailyYourScore,
          textAlign: TextAlign.center,
          style: AppTextStyles.label.copyWith(
            fontWeight: FontWeight.w500,
            color: AppColors.textMuted,
          ),
        ),
        const SizedBox(height: AppSpacing.s8),
        Text(
          formatScore(status.totalScore, lang),
          textAlign: TextAlign.center,
          style: AppTextStyles.scoreHero.copyWith(
            fontSize: 80,
            color: AppColors.accentText,
          ),
        ),
        const SizedBox(height: AppSpacing.s8),
        Text(
          l.dailyOutOf(formatScore(DailyScreen.maxScore, lang)),
          textAlign: TextAlign.center,
          style: AppTextStyles.body.copyWith(color: AppColors.textMuted),
        ),
        const SizedBox(height: AppSpacing.s20),
        Center(
          child: ScoreSquareGround(
            // Narrow phones (360 px) scale the two rows down a little.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _squares(l, lang, l.gameOverLabelYear, [
                    for (final r in status.rounds) r.yearScore,
                  ]),
                  const SizedBox(height: AppSpacing.s8),
                  _squares(l, lang, l.gameOverLabelLocation, [
                    for (final r in status.rounds) r.locationScore,
                  ]),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.s24),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: AppSpacing.s12,
          runSpacing: AppSpacing.s12,
          children: [
            AppButton(
              label: l.dailyShare,
              size: AppButtonSize.large,
              leadingIcon: LucideIcons.share2,
              onPressed: () => _share(status),
            ),
            AppButton(
              label: l.dailyViewAnswers,
              size: AppButtonSize.large,
              variant: AppButtonVariant.secondary,
              onPressed: s.busy ? null : _openGame,
            ),
          ],
        ),
        _actionError(l, s),
        const SizedBox(height: AppSpacing.s24),
        _countdownStrip(l, s),
      ],
    );
  }

  Widget _squares(
    AppLocalizations l,
    String lang,
    String label,
    List<int> scores,
  ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 56,
          child: Text(
            label,
            style: AppTextStyles.labelSmall.copyWith(
              fontWeight: FontWeight.w500,
              color: AppColors.onDockMuted,
            ),
          ),
        ),
        for (var i = 0; i < scores.length; i++) ...[
          if (i > 0) const SizedBox(width: AppSpacing.s6),
          ScoreSquare(
            score: scores[i],
            semanticLabel: l.gameOverSquareSemantic(
              formatScore(scores[i], lang),
            ),
          ),
        ],
      ],
    );
  }

  Widget _countdownStrip(AppLocalizations l, DailyViewState s) {
    final time = formatCountdown(Duration(seconds: s.remainingSeconds));
    return Container(
      padding: const EdgeInsets.only(top: AppSpacing.s20),
      decoration: const BoxDecoration(
        border: Border(
          top: BorderSide(color: AppColors.border, width: AppSizes.borderWidth),
        ),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.s16,
        runSpacing: AppSpacing.s12,
        children: [
          // One label, no live region: a counter read out every second
          // would drown the screen reader.
          Semantics(
            container: true,
            label: l.dailyCountdownSemantic(time),
            excludeSemantics: true,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l.dailyNextIn,
                  style: AppTextStyles.label.copyWith(
                    fontWeight: FontWeight.w500,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(width: AppSpacing.s12),
                Text(
                  time,
                  key: const ValueKey('daily-countdown'),
                  style: AppTextStyles.title2.copyWith(
                    fontSize: 26,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          AppButton(
            label: l.dailyWhileWaiting,
            size: AppButtonSize.small,
            variant: AppButtonVariant.text,
            onPressed: () => context.go(AppRoutes.play),
          ),
        ],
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
