import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/models/guess_models.dart';
import 'game_over_providers.dart';

/// The "Source" action of a story (A11.2), or null when the story has no
/// usable http(s) source ([RoundStory.sourceUri]). Opens a NEW tab through
/// [ShareActions.openUrl] (`window.open(url, '_blank',
/// 'noopener,noreferrer')` on the web); a refused pop-up is ignored.
void Function()? storySourceOpener(WidgetRef ref, RoundStory? story) {
  final uri = story?.sourceUri;
  if (uri == null) return null;
  return () async {
    try {
      await ref.read(shareActionsProvider).openUrl(uri);
    } on Object {
      // Nothing to recover: the story stays readable.
    }
  };
}
