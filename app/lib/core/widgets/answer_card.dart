import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'app_button.dart';
import 'place_year_text.dart';
import 'story_card.dart';

/// White answer card on the result photo (A12.2): "Doğru cevap", place ·
/// year, the source line, the first lines of the story with "Devamını oku"
/// (the story dialog) and, when the round has hint cards, a button that
/// opens them. At most [AppSizes.answerCardMaxWidth] wide.
class AnswerCard extends StatelessWidget {
  const AnswerCard({
    super.key,
    required this.eyebrow,
    required this.place,
    required this.years,
    this.sourceLine,
    this.story,
    this.storyLabels,
    this.onOpenStorySource,
    this.storyLines = 2,
    this.hintsLabel,
    this.onHints,
    this.hintsOpen = false,
    this.compact = false,
    this.phone = false,
  });

  /// Phone result (A12.4b): tight paddings, small eyebrow and source.
  final bool phone;

  /// "Doğru cevap · Cezayir": one line, cut with an ellipsis.
  final String eyebrow;

  /// "Boğaz kıyısı, İstanbul"; null/empty = only the years.
  final String? place;

  /// "1907", "1870–1879", "MÖ 20 – MS 15": kept whole, moves down to the
  /// next line when it does not fit after the place ([PlaceYearText]).
  /// null when the place already ends with the year.
  final String? years;
  final String? sourceLine;
  final String? story;
  final StoryLabels? storyLabels;
  final VoidCallback? onOpenStorySource;

  /// Preview lines of the story (0 = no preview, only "Devamını oku").
  final int storyLines;

  /// "İpuçları"; null = no button.
  final String? hintsLabel;
  final VoidCallback? onHints;

  /// The hints panel is open (the button shows as selected).
  final bool hintsOpen;

  /// Smaller title and paddings (low windows).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final storyText = story;
    final labels = storyLabels;
    final readMore = storyText != null && labels != null
        ? StoryLink(
            key: const ValueKey('story-read-more'),
            label: labels.readMore,
            semanticLabel: '${labels.readMore}: ${labels.title}',
            onTap: () => showStoryDialog(
              context,
              labels: labels,
              text: storyText,
              onOpenSource: onOpenStorySource,
            ),
          )
        : null;
    return Container(
      key: const ValueKey('answer-card'),
      constraints: const BoxConstraints(maxWidth: AppSizes.answerCardMaxWidth),
      padding: phone
          ? const EdgeInsets.symmetric(
              horizontal: AppSpacing.s14,
              vertical: AppSpacing.s8,
            )
          : EdgeInsets.all(compact ? AppSpacing.s12 : AppSpacing.s16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              eyebrow,
              key: const ValueKey('answer-eyebrow'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.answerEyebrow.copyWith(
                fontSize: phone ? AppSizes.answerSmallText : null,
              ),
            ),
            SizedBox(height: phone ? AppSizes.hairGap : AppSpacing.s4),
            Semantics(
              header: true,
              child: PlaceYearText(
                key: const ValueKey('answer-title'),
                yearsKey: const ValueKey('answer-years'),
                place: place,
                years: years,
                style: compact || phone
                    ? AppTextStyles.answerTitleSmall
                    : AppTextStyles.answerTitle,
              ),
            ),
            if (sourceLine != null) ...[
              SizedBox(height: phone ? AppSizes.hairGap : AppSpacing.s4),
              Text(
                sourceLine!,
                style: AppTextStyles.answerBody.copyWith(
                  fontSize: phone ? AppSizes.answerSmallText : null,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            if (storyText != null && storyLines > 0) ...[
              const SizedBox(height: AppSpacing.s8),
              Text(
                storyText,
                key: const ValueKey('answer-story'),
                style: AppTextStyles.answerBody.copyWith(
                  color: AppColors.textPrimary,
                ),
                maxLines: storyLines,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            if (readMore != null || hintsLabel != null) ...[
              const SizedBox(height: AppSpacing.s4),
              Wrap(
                spacing: AppSpacing.s12,
                runSpacing: AppSpacing.s4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ?readMore,
                  if (hintsLabel != null)
                    AppButton(
                      key: const ValueKey('answer-hints-button'),
                      label: hintsLabel!,
                      variant: hintsOpen
                          ? AppButtonVariant.tonal
                          : AppButtonVariant.secondary,
                      size: AppButtonSize.small,
                      leadingIcon: LucideIcons.lightbulb,
                      onPressed: onHints,
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
