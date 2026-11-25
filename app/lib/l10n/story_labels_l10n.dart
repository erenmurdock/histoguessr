import '../core/widgets/story_card.dart';
import 'app_localizations.dart';

extension StoryLabelsL10n on AppLocalizations {
  /// Texts of the story card and its "Read more" dialog (A11.2).
  StoryLabels get storyLabels => StoryLabels(
    title: resultStoryTitle,
    readMore: resultStoryReadMore,
    close: resultStoryClose,
    source: resultStorySource,
    newTab: legalOpensInNewTab,
  );
}
