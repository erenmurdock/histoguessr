import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_page_theme.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import 'inline_score_bar.dart';
import 'place_year_text.dart';
import 'skeleton_box.dart';
import 'text_link.dart';

/// One played photo of the game-over page (ready-made texts).
class RoundPhoto {
  const RoundPhoto({
    required this.image,
    required this.title,
    required this.years,
    required this.lines,
    required this.scoreText,
    required this.yearScore,
    required this.yearText,
    required this.placeScore,
    required this.placeText,
    required this.semanticLabel,
    this.location,
    this.tag,
    this.onStory,
  });

  /// null = nothing to load: the skeleton stays.
  final ImageProvider? image;
  final String title;

  /// null when [title] already ends with the year.
  final String? years;

  /// "Cezayir", a small line of its own under the title.
  final String? location;

  /// "Sen 1968 dedin · 5 yıl", "118 km uzakta", "İpucu −500".
  final List<String> lines;
  final String scoreText;
  final int yearScore;
  final String yearText;
  final int placeScore;
  final String placeText;
  final String semanticLabel;

  /// "AI canlandırma" on the photo.
  final String? tag;
  final VoidCallback? onStory;
}

class RoundPhotoLabels {
  const RoundPhotoLabels({
    required this.year,
    required this.place,
    required this.story,
    required this.storySemantic,
  });

  final String year;
  final String place;
  final String story;
  final String Function(String title) storySemantic;
}

/// The played photos as cards (A12.4b, design 04). Wide: equal columns that
/// fill the given height; the photos share one height and the bars one line,
/// however long the titles are. Phone: one card under the other; [sideBySide]
/// puts the photo next to the texts (tablets).
class RoundPhotoCards extends StatelessWidget {
  const RoundPhotoCards({
    super.key,
    required this.rounds,
    required this.labels,
    required this.columns,
    this.sideBySide = false,
  });

  final List<RoundPhoto> rounds;
  final RoundPhotoLabels labels;
  final bool columns;
  final bool sideBySide;

  bool get _anyStory => rounds.any((r) => r.onStory != null);

  @override
  Widget build(BuildContext context) {
    if (!columns) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < rounds.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.s12),
            _card(rounds[i]),
          ],
        ],
      );
    }
    Widget row(Widget Function(RoundPhoto r) cell) => Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < rounds.length; i++) ...[
          if (i > 0) const SizedBox(width: AppSpacing.s16),
          Expanded(child: cell(rounds[i])),
        ],
      ],
    );
    return Stack(
      children: [
        Positioned.fill(child: row((_) => _ground(null))),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: AppPageSizes.overPhotoMin,
                ),
                child: Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.s10),
                  child: row(
                    (r) => Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.s12,
                      ),
                      child: _photo(r),
                    ),
                  ),
                ),
              ),
            ),
            IntrinsicHeight(
              child: row(
                (r) => Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.s12,
                    AppSpacing.s10,
                    AppSpacing.s12,
                    AppSpacing.s4,
                  ),
                  child: _texts(r, spread: true),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _ground(Widget? child) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.card),
    ),
    child: child,
  );

  Widget _card(RoundPhoto r) => _ground(
    Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s12,
        AppSpacing.s10,
        AppSpacing.s12,
        AppSpacing.s4,
      ),
      child: sideBySide
          ? IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.s6),
                    child: SizedBox(
                      width: AppPageSizes.overRowPhoto,
                      child: _photo(r),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s20),
                  Expanded(child: _texts(r, spread: true)),
                ],
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: AppPageSizes.overPhotoPhone, child: _photo(r)),
                const SizedBox(height: AppSpacing.s10),
                _texts(r),
                if (r.onStory == null) const SizedBox(height: AppSpacing.s10),
              ],
            ),
    ),
  );

  Widget _photo(RoundPhoto r) {
    final image = r.image;
    final tag = r.tag;
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.small),
        child: Stack(
          children: [
            const Positioned.fill(child: SkeletonBox()),
            if (image != null)
              Positioned.fill(
                child: Image(
                  image: image,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            if (tag != null)
              Positioned(
                left: AppSpacing.s8,
                top: AppSpacing.s8,
                child: _badge(
                  tag,
                  AppPageText.body(
                    13,
                    weight: FontWeight.w600,
                    color: AppColors.onDock,
                  ),
                  AppColors.dock,
                ),
              ),
            Positioned(
              right: AppSpacing.s8,
              bottom: AppSpacing.s8,
              child: _badge(
                r.scoreText,
                AppPageText.display(26, color: AppColors.onAccent, height: 1),
                AppColors.accent,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _badge(String text, TextStyle style, Color color) => DecoratedBox(
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(AppRadius.small),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s8,
        vertical: AppSpacing.s4,
      ),
      child: Text(text, maxLines: 1, style: style),
    ),
  );

  /// [spread]: extra height goes between the texts and the bars, so the bars
  /// of neighbouring cards stay on one line.
  Widget _texts(RoundPhoto r, {bool spread = false}) {
    final story = r.onStory;
    final head = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PlaceYearText(
          place: r.title,
          years: r.years,
          style: AppPageText.display(24),
        ),
        if (r.location case final location?)
          Text(
            location,
            key: const ValueKey('round-location'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppPageText.body(
              14,
              weight: FontWeight.w600,
              color: AppColors.textMuted,
              height: 1.3,
            ),
          ),
        const SizedBox(height: AppSpacing.s4),
        for (final line in r.lines)
          Text(
            line,
            style: AppPageText.body(
              15,
              color: AppColors.textSecondary,
              height: 1.3,
            ),
          ),
      ],
    );
    final bars = Column(
      children: [
        _bar(labels.year, r.yearScore, r.yearText),
        const SizedBox(height: AppSpacing.s4),
        _bar(labels.place, r.placeScore, r.placeText),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: spread ? MainAxisSize.max : MainAxisSize.min,
      children: [
        Semantics(
          container: true,
          label: r.semanticLabel,
          excludeSemantics: true,
          child: head,
        ),
        if (spread) const Spacer(),
        const SizedBox(height: AppSpacing.s8),
        ExcludeSemantics(child: bars),
        if (story != null)
          TextLink(
            label: labels.story,
            semanticLabel: labels.storySemantic(r.title),
            strong: true,
            onTap: story,
          )
        else if (spread)
          SizedBox(height: _anyStory ? 44 : AppSpacing.s8),
      ],
    );
  }

  Widget _bar(String label, int value, String text) => InlineScoreBar(
    label: label,
    value: value,
    valueText: text,
    semanticLabel: label,
  );
}
