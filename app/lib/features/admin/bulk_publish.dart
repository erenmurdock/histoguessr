import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/game_error.dart';
import '../../core/api/models/admin_models.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_sizes.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/widgets/admin_notice.dart';
import '../../core/widgets/admin_progress_bar.dart';
import '../../core/widgets/app_button.dart';
import '../../l10n/admin_l10n.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/game_error_l10n.dart';
import 'admin_providers.dart';

/// One image the server refused to publish in a bulk run (R1).
class PublishFailure {
  const PublishFailure({
    required this.id,
    required this.title,
    required this.error,
    this.problems = const [],
  });

  final String id;

  /// Internal title (admin only).
  final String title;
  final GameError error;

  /// The server's own `publish_problems`; empty when the refusal was another
  /// one or the reasons could not be read.
  final List<String> problems;
}

/// What a bulk run did. Images that were never tried are in [untried].
class PublishRunResult {
  const PublishRunResult({
    required this.published,
    required this.failures,
    required this.untried,
    this.stoppedBy,
  });

  final List<String> published;
  final List<PublishFailure> failures;
  final List<String> untried;

  /// The error that ended the run early (access, session or network); null
  /// when it ran through or the admin stopped it.
  final GameError? stoppedBy;
}

/// Errors every further image would meet as well.
bool _endsRun(GameError error) => switch (error) {
  AdminRequired() || MfaRequired() || NotAuthenticated() => true,
  NetworkError() => true,
  _ => false,
};

/// Publishes [images] one after the other, in order (R1).
///
/// There is no bulk rule anywhere: each image goes through the same
/// `admin_set_image_status` as the form's "Publish" button, so the server
/// judges it by the same rules. A refused image is noted with its reasons and
/// the next one follows. [shouldStop] is asked before each image.
///
/// Takes the [ProviderContainer]: the admin may leave the page while one
/// image is under way, and the pool must still be reloaded.
Future<PublishRunResult> publishDraftImages(
  ProviderContainer container,
  List<AdminImage> images, {
  required bool Function() shouldStop,
  required void Function(int done) onProgress,
}) async {
  final api = container.read(gameApiProvider);
  final published = <String>[];
  final failures = <PublishFailure>[];
  GameError? stoppedBy;
  var next = 0;
  while (next < images.length && !shouldStop()) {
    final image = images[next];
    try {
      await api.adminSetImageStatus(
        image.id,
        revision: image.revision,
        status: AdminImageStatus.published,
      );
      published.add(image.id);
    } on Object catch (e) {
      final error = GameError.fromException(e);
      if (_endsRun(error)) {
        stoppedBy = error;
        break;
      }
      var problems = const <String>[];
      if (error is AdminImageError && error.code == 'not_publishable') {
        try {
          problems = (await api.adminGetImage(image.id)).publishProblems;
        } on Object {
          // The general text is shown; a lasting problem (access, network)
          // ends the run at the next image.
        }
      }
      failures.add(
        PublishFailure(
          id: image.id,
          title: image.internalTitle,
          error: error,
          problems: problems,
        ),
      );
    }
    next++;
    onProgress(next);
  }
  // Without access a reload would only fail again; the gate takes over.
  if (stoppedBy is! AdminRequired && stoppedBy is! MfaRequired) {
    container.invalidate(adminImagesProvider);
    container.invalidate(adminPoolStatsProvider);
  }
  return PublishRunResult(
    published: published,
    failures: failures,
    untried: [for (final i in images.skip(next)) i.id],
    stoppedBy: stoppedBy,
  );
}

/// The reasons of one refusal, in the words of the form.
String publishFailureText(AppLocalizations l, PublishFailure f) {
  if (f.problems.isNotEmpty) {
    return [
      for (final p in f.problems) l.adminPublishRuleText(p, problem: true),
    ].join(' · ');
  }
  final e = f.error;
  return e is AdminImageError
      ? l.adminImageErrorMessage(e.code)
      : l.messageFor(e);
}

/// The sentence on top of the result.
String publishResultMessage(AppLocalizations l, PublishRunResult r) {
  final done = r.published.length;
  final failed = r.failures.length;
  final stop = r.stoppedBy;
  return [
    if (failed > 0)
      l.adminPublishPartial(done, failed)
    else if (done > 0 || stop == null)
      l.adminPublishDone(done),
    if (stop != null) l.messageFor(stop),
    if (r.untried.isNotEmpty) l.adminPublishUntried(r.untried.length),
  ].join(' ');
}

/// Progress of a running bulk publish: count, bar and the stop button.
class PublishProgress extends StatelessWidget {
  const PublishProgress({
    super.key,
    required this.done,
    required this.total,
    required this.stopping,
    required this.onStop,
  });

  final int done;
  final int total;
  final bool stopping;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminProgressBar(
          value: total == 0 ? 0 : done / total,
          semanticLabel: l.adminPublishProgressLabel,
        ),
        const SizedBox(height: AppSpacing.s8),
        Wrap(
          spacing: AppSpacing.s12,
          runSpacing: AppSpacing.s8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                stopping
                    ? l.adminPublishStopping
                    : l.adminPublishProgress(done, total),
                style: AppTextStyles.body.copyWith(
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            AppButton(
              label: l.adminPublishStop,
              variant: AppButtonVariant.secondary,
              size: AppButtonSize.medium,
              onPressed: stopping ? null : onStop,
            ),
          ],
        ),
      ],
    );
  }
}

/// Result of a bulk publish: the counts, then every refused image with its
/// reasons.
class PublishResultView extends StatelessWidget {
  const PublishResultView({super.key, required this.result});

  final PublishRunResult result;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final failures = result.failures;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminNotice(
          message: publishResultMessage(l, result),
          isError: failures.isNotEmpty || result.stoppedBy != null,
        ),
        if (failures.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.s8),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.s14,
              vertical: AppSpacing.s4,
            ),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(
                width: AppSizes.borderWidth,
                color: AppColors.border,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final f in failures)
                  Padding(
                    key: ValueKey('publish-failure-${f.id}'),
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.s8,
                    ),
                    child: MergeSemantics(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            f.title,
                            style: AppTextStyles.adminFieldLabel.copyWith(
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            publishFailureText(l, f),
                            style: AppTextStyles.bodySmall.copyWith(
                              color: AppColors.danger,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
