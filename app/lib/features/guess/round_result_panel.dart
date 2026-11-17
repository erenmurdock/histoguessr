import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/models/guess_models.dart';
import '../../core/format/score_format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/score_bar.dart';
import '../../l10n/app_localizations.dart';
import '../../core/year/year_scale.dart';

/// Temporary round summary (A5.4 brings the real result screen): round score,
/// year / location scores, the answer title, and "Next round" / "Finish".
/// [result] null = the round was closed by time (0 points, no answer).
class RoundResultPanel extends StatelessWidget {
  const RoundResultPanel({
    super.key,
    required this.result,
    required this.isLastRound,
    required this.onNext,
    required this.languageCode,
    this.errorText,
  });

  final GuessResult? result;
  final bool isLastRound;
  final VoidCallback? onNext;
  final String languageCode;

  /// Inline error of the last "next" attempt.
  final String? errorText;

  String _yearRange(AppLocalizations l, RoundAnswer a) {
    String f(int y) => formatYear(y, bcLabel: l.eraBc, adLabel: l.eraAd);
    return a.yearMin == a.yearMax
        ? f(a.yearMin)
        : '${f(a.yearMin)} – ${f(a.yearMax)}';
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final r = result;
    final timedOut = r == null || r.timedOut;
    final tr = languageCode == 'tr';
    final title = r == null
        ? null
        : (tr ? r.answer.resultTitleTr : r.answer.resultTitleEn);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            child: Text(
              timedOut ? l.guessResultTimedOut : l.guessResultTitle,
              style: AppTextStyles.title2,
            ),
          ),
          const SizedBox(height: AppSpacing.s8),
          if (timedOut)
            Text(
              l.guessResultTimedOutBody,
              style: AppTextStyles.caption.copyWith(color: AppColors.textMuted),
            ),
          const SizedBox(height: AppSpacing.s12),
          Text(
            l.guessResultRoundScore,
            style: AppTextStyles.caption.copyWith(color: AppColors.textMuted),
          ),
          Text(
            formatScore(r?.score.roundScore ?? 0, languageCode),
            key: const ValueKey('round-score'),
            style: AppTextStyles.scoreHero,
          ),
          if (r != null && !r.timedOut) ...[
            const SizedBox(height: AppSpacing.s16),
            _ScoreRow(
              label: l.guessResultYear,
              value: r.score.yearScore,
              languageCode: languageCode,
            ),
            const SizedBox(height: AppSpacing.s12),
            _ScoreRow(
              label: l.guessResultLocation,
              value: r.score.locationScore,
              languageCode: languageCode,
            ),
            if (r.score.hintPenalty > 0) ...[
              const SizedBox(height: AppSpacing.s12),
              Text(
                '${l.guessResultHintPenalty}: −${formatScore(r.score.hintPenalty, languageCode)}',
                style: AppTextStyles.caption.copyWith(color: AppColors.danger),
              ),
            ],
            const SizedBox(height: AppSpacing.s16),
            if (title != null && title.isNotEmpty)
              Text(title, style: AppTextStyles.title3),
            const SizedBox(height: AppSpacing.s4),
            Text(
              l.guessResultCorrectYear(_yearRange(l, r.answer)),
              style: AppTextStyles.caption.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            if (r.score.distanceKm != null)
              Text(
                l.guessResultDistance(
                  formatScore(r.score.distanceKm!.round(), languageCode),
                ),
                style: AppTextStyles.caption.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
          ],
          const SizedBox(height: AppSpacing.s20),
          if (errorText != null) ...[
            Text(
              errorText!,
              style: AppTextStyles.caption.copyWith(color: AppColors.danger),
            ),
            const SizedBox(height: AppSpacing.s12),
          ],
          AppButton(
            label: isLastRound ? l.guessFinish : l.guessNextRound,
            onPressed: onNext,
            size: AppButtonSize.large,
            fullWidth: true,
            trailingIcon: LucideIcons.arrowRight,
          ),
        ],
      ),
    );
  }
}

class _ScoreRow extends StatelessWidget {
  const _ScoreRow({
    required this.label,
    required this.value,
    required this.languageCode,
  });

  final String label;
  final int value;
  final String languageCode;

  @override
  Widget build(BuildContext context) {
    final text = formatScore(value, languageCode);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: AppTextStyles.label),
            Text(text, style: AppTextStyles.label),
          ],
        ),
        const SizedBox(height: AppSpacing.s8),
        ScoreBar(value: value, semanticLabel: '$label $text'),
      ],
    );
  }
}
