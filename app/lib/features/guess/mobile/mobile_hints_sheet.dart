import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/format/score_format.dart';
import '../../../core/game/game_rules.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_sizes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/fade_slide_in.dart';
import '../../../core/widgets/hint_card_tile.dart';
import '../../../l10n/app_localizations.dart';
import '../../../l10n/game_error_l10n.dart';
import '../guess_controller.dart';

/// Opens the hints sheet (A9.1a). [readOnly] = the round result: every hint
/// card of the closed round (A11.1; the revealed ones from an older server),
/// no "reveal next". [onBuilt] hands the
/// sheet's own context to the caller, so the screen can close exactly this
/// sheet when the phase changes (time up, submit, next round).
Future<void> showMobileHintsSheet(
  BuildContext context, {
  required String gameId,
  required bool readOnly,
  required void Function(BuildContext sheetContext) onBuilt,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    barrierColor: AppColors.scrim.withValues(alpha: 0.6),
    constraints: const BoxConstraints(maxWidth: AppSizes.mobileContentMaxWidth),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.card)),
    ),
    builder: (sheetContext) {
      onBuilt(sheetContext);
      return MobileHintsSheet(gameId: gameId, readOnly: readOnly);
    },
  );
}

/// Content of the hints sheet: the revealed hints (live, from the same
/// controller as the screen) and, while guessing, a "reveal next hint" button
/// that states its cost (from [GameRules.hintPenaltyPoints]).
class MobileHintsSheet extends ConsumerStatefulWidget {
  const MobileHintsSheet({
    super.key,
    required this.gameId,
    required this.readOnly,
  });

  final String gameId;
  final bool readOnly;

  @override
  ConsumerState<MobileHintsSheet> createState() => _MobileHintsSheetState();
}

class _MobileHintsSheetState extends ConsumerState<MobileHintsSheet> {
  /// Cards there when the sheet opened: only later ones slide in (A12.3).
  int? _initialCount;

  String get gameId => widget.gameId;
  bool get readOnly => widget.readOnly;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final s = ref.watch(guessControllerProvider(gameId));
    final controller = ref.read(guessControllerProvider(gameId).notifier);
    final points = formatScore(GameRules.hintPenaltyPoints, lang);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.7;
    // The result (read-only) lists every card of the closed round (A11.1).
    final hints = readOnly ? s.resultHints : s.hints;
    final initial = _initialCount ??= hints.length;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSizes.mobileSidePadding,
          0,
          AppSizes.mobileSidePadding,
          AppSpacing.s16 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      l.guessHintsSheetTitle,
                      style: AppTextStyles.title2,
                    ),
                  ),
                ),
                AppIconButton(
                  icon: LucideIcons.x,
                  semanticLabel: l.guessHintsSheetClose,
                  variant: AppIconButtonVariant.outline,
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s12),
            Flexible(
              child: hints.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.s12),
                      child: Text(
                        readOnly
                            ? l.guessHintsSheetNone
                            : l.guessHintsSheetEmpty(points),
                        style: AppTextStyles.body.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    )
                  : ListView.separated(
                      key: const ValueKey('hints-sheet-list'),
                      shrinkWrap: true,
                      itemCount: hints.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AppSpacing.s8),
                      itemBuilder: (context, i) {
                        final hint = hints[i];
                        final title = lang == 'tr'
                            ? hint.titleTr
                            : hint.titleEn;
                        final body = lang == 'tr' ? hint.bodyTr : hint.bodyEn;
                        return FadeSlideIn(
                          key: ValueKey('hint-in-${hint.position}'),
                          enabled: i >= initial,
                          from: const Offset(-AppMotion.hintInShift, 0),
                          duration: AppMotion.hintIn,
                          child: HintCardTile(
                            number: hint.position,
                            title: title,
                            body: body,
                            semanticLabel: l.guessHintSemantic(
                              hint.position,
                              title,
                              body,
                            ),
                          ),
                        );
                      },
                    ),
            ),
            if (!readOnly) ...[
              if (s.actionError != null) ...[
                const SizedBox(height: AppSpacing.s8),
                Text(
                  l.messageFor(s.actionError!),
                  key: const ValueKey('action-error'),
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.danger,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.s12),
              AppButton(
                label: l.guessHintsSheetNext,
                suffixLabel: l.guessHintsSheetNextCost(points),
                variant: AppButtonVariant.secondary,
                size: AppButtonSize.large,
                fullWidth: true,
                leadingIcon: LucideIcons.lightbulb,
                leadingIconColor: AppColors.accentText,
                onPressed: s.canRevealHint ? controller.revealHint : null,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
