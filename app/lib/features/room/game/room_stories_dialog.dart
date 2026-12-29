import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_page_theme.dart';
import '../../../core/theme/app_room_theme.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_confirm_dialog.dart';
import '../../../core/widgets/film_header.dart';
import '../../../core/widgets/story_card.dart';
import '../../../l10n/app_localizations.dart';
import '../../../l10n/story_labels_l10n.dart';
import '../../game_over/open_story_source.dart';
import '../room_state.dart';
import 'room_answer_text.dart';
import 'room_game_actions.dart';
import 'room_round_parts.dart';

AppButton _closeButton(BuildContext context, AppLocalizations l) => AppButton(
  key: const ValueKey('room-window-close'),
  label: l.roomClose,
  variant: AppButtonVariant.outlined,
  size: AppButtonSize.page,
  height: AppPageSizes.buttonNavyHeight,
  fontSize: AppPageSizes.buttonNavyText,
  fullWidth: true,
  onPressed: () => Navigator.of(context).pop(),
);

/// The five photos with their answers and stories, after the game.
class RoomStoriesDialog extends ConsumerWidget {
  const RoomStoriesDialog({super.key, required this.rounds});

  final List<RoomRound> rounds;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    return PageDialog(
      key: const ValueKey('room-stories-window'),
      title: l.roomStories,
      maxWidth: AppRoomSizes.storiesDialog,
      children: [
        for (final r in rounds) ...[
          _round(ref, l, lang, r),
          const SizedBox(height: AppSpacing.s20),
        ],
        _closeButton(context, l),
      ],
    );
  }

  Widget _round(
    WidgetRef ref,
    AppLocalizations l,
    String lang,
    RoomRound round,
  ) {
    final answer = round.answer == null
        ? null
        : RoomAnswerText.of(l, lang, round.answer!);
    final story = round.story;
    final small = AppPageText.body(
      15,
      height: 1.3,
      color: AppColors.textSecondary,
    );
    final facts = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            '${round.roundNumber}. ${answer?.line ?? l.roomNoAnswer}',
            style: AppPageText.display(24),
          ),
        ),
        if (answer?.place case final place?) Text(place, style: small),
        if (answer?.credit case final credit?) Text(credit, style: small),
      ],
    );
    final photo = RoomThumb(
      image: round.image,
      width: AppRoomSizes.storyPhoto,
      height: AppRoomSizes.storyPhotoHeight,
    );
    return Column(
      key: ValueKey('room-story-${round.roundNumber}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) =>
              box.maxWidth < 2.2 * AppRoomSizes.storyPhoto
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    photo,
                    const SizedBox(height: AppSpacing.s8),
                    facts,
                  ],
                )
              : Row(
                  children: [
                    photo,
                    const SizedBox(width: AppSpacing.s16),
                    Expanded(child: facts),
                  ],
                ),
        ),
        const SizedBox(height: AppSpacing.s8),
        if (story == null)
          Text(l.roomNoStory, style: small)
        else
          StoryCard(
            labels: l.storyLabels,
            text: story.textFor(lang),
            fullText: true,
            onOpenSource: storySourceOpener(ref, story),
          ),
      ],
    );
  }
}

/// The phone's window with "Copy" and "WhatsApp".
class RoomShareDialog extends StatelessWidget {
  const RoomShareDialog({super.key, required this.actions});

  final RoomGameActions actions;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    Widget button(
      String key,
      String label,
      VoidCallback run,
      AppButtonVariant variant,
    ) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s10),
      child: AppButton(
        key: ValueKey(key),
        label: label,
        variant: variant,
        size: AppButtonSize.page,
        height: AppPageSizes.buttonNavyHeight,
        fontSize: AppPageSizes.buttonNavyText,
        fullWidth: true,
        onPressed: () {
          Navigator.of(context).pop();
          run();
        },
      ),
    );
    return PageDialog(
      key: const ValueKey('room-share-window'),
      title: l.roomShareResult,
      maxWidth: AppRoomSizes.shareDialog,
      sheet: isPhonePage(context),
      children: [
        button(
          'room-copy',
          l.gameOverCopyText,
          actions.copyResult,
          AppButtonVariant.primary,
        ),
        button(
          'room-whatsapp',
          l.roomWhatsAppShort,
          actions.whatsAppResult,
          AppButtonVariant.navy,
        ),
        _closeButton(context, l),
      ],
    );
  }
}
