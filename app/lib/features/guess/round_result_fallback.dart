import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../l10n/app_localizations.dart';

/// Result view without an answer: the round was closed by the server by time
/// (0 points, the answer is not available). The full result screen needs the
/// `submit_guess` answer, which this path never received.
class RoundResultFallback extends StatelessWidget {
  const RoundResultFallback({
    super.key,
    required this.isLastRound,
    required this.onNext,
    required this.nextFocusNode,
    this.errorText,
  });

  final bool isLastRound;
  final VoidCallback? onNext;
  final FocusNode nextFocusNode;

  /// Inline error of the last "next" attempt.
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            child: Text(l.guessResultTimedOut, style: AppTextStyles.title2),
          ),
          const SizedBox(height: AppSpacing.s8),
          Text(
            l.guessResultTimedOutBody,
            style: AppTextStyles.caption.copyWith(color: AppColors.textMuted),
          ),
          const SizedBox(height: AppSpacing.s20),
          if (errorText != null) ...[
            Text(
              errorText!,
              key: const ValueKey('action-error'),
              style: AppTextStyles.caption.copyWith(color: AppColors.danger),
            ),
            const SizedBox(height: AppSpacing.s12),
          ],
          AppButton(
            label: isLastRound ? l.guessSeeResults : l.guessNextRound,
            onPressed: onNext,
            focusNode: nextFocusNode,
            size: AppButtonSize.large,
            fullWidth: true,
            trailingIcon: LucideIcons.arrowRight,
          ),
        ],
      ),
    );
  }
}
