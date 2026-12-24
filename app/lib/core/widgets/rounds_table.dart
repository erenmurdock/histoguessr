import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'interactive_surface.dart';
import 'place_year_text.dart';
import 'skeleton_box.dart';

/// Column headings of the rounds table (ready-made, already upper case).
class RoundsTableLabels {
  const RoundsTableLabels({
    required this.title,
    required this.photo,
    required this.answer,
    required this.guess,
    required this.year,
    required this.location,
    required this.total,
    this.storyShow,
    this.storyHide,
  });

  final String title;
  final String photo;
  final String answer;
  final String guess;
  final String year;
  final String location;
  final String total;

  /// A11.2: "Show story" / "Hide story" (needed when a row has a story).
  final String? storyShow;
  final String? storyHide;
}

/// One table row, all texts ready (formatted, translated).
class RoundsTableRow {
  const RoundsTableRow({
    required this.thumb,
    required this.answerTitle,
    required this.answerYears,
    required this.kindLabel,
    required this.guessMain,
    required this.guessDetail,
    required this.yearScore,
    required this.locationScore,
    required this.total,
    required this.penalty,
    required this.semanticLabel,
    this.story,
  });

  /// Small photo; null shows the skeleton only.
  final ImageProvider? thumb;

  /// "Galata Köprüsü".
  final String answerTitle;

  /// "1905", "MS 79–90": kept whole after the title ([PlaceYearText]).
  final String answerYears;

  /// "Gercek fotograf" / "AI canlandirma".
  final String kindLabel;

  /// "MS 1900" or "Tahmin yok".
  final String guessMain;

  /// "5 yil · 303 km"; null when there was no guess.
  final String? guessDetail;
  final String yearScore;
  final String locationScore;
  final String total;

  /// "-500" under the total when hints cost points; null otherwise.
  final String? penalty;

  /// One sentence for screen readers.
  final String semanticLabel;

  /// A11.2: the round's story card, shown under the row behind a
  /// "Show story" toggle; null = no story (no toggle).
  final Widget? story;
}

/// Rounds card of the Game Over screen (A5.5): horizontally scrollable table
/// (at least [minTableWidth] wide). A11.2: a row with a story gets a
/// "Show story" toggle under it; the story opens below the row.
class RoundsTable extends StatefulWidget {
  const RoundsTable({super.key, required this.labels, required this.rows});

  static const double minTableWidth = 720;
  static const double thumbWidth = 88;
  static const double thumbHeight = 58;
  static const double _edge = AppSpacing.s24;
  static const double _numberWidth = 84;
  static const double _totalWidth = 92;

  final RoundsTableLabels labels;
  final List<RoundsTableRow> rows;

  @override
  State<RoundsTable> createState() => _RoundsTableState();
}

class _RoundsTableState extends State<RoundsTable> {
  static const double minTableWidth = RoundsTable.minTableWidth;
  static const double thumbWidth = RoundsTable.thumbWidth;
  static const double _edge = RoundsTable._edge;
  static const double _numberWidth = RoundsTable._numberWidth;
  static const double _totalWidth = RoundsTable._totalWidth;

  /// Rows (by index) whose story is open.
  final Set<int> _open = {};

  RoundsTableLabels get labels => widget.labels;
  List<RoundsTableRow> get rows => widget.rows;

  static final TextStyle _head = AppTextStyles.caption.copyWith(
    fontWeight: FontWeight.w600,
    letterSpacing: 0.5,
    color: AppColors.textMuted,
  );

  static const List<FontFeature> _tabular = [FontFeature.tabularFigures()];

  static const BoxDecoration _topBorder = BoxDecoration(
    border: Border(
      top: BorderSide(width: AppSizes.borderWidth, color: AppColors.border),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          width: AppSizes.borderWidth,
          color: AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.s24,
              AppSpacing.s20,
              AppSpacing.s24,
              AppSpacing.s12,
            ),
            child: Semantics(
              header: true,
              child: Text(labels.title, style: AppTextStyles.title2),
            ),
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth < minTableWidth
                  ? minTableWidth
                  : constraints.maxWidth;
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: width,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _headRow(),
                      for (var i = 0; i < rows.length; i++) _row(i, rows[i]),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _cells({
    required Widget photo,
    required Widget answer,
    required Widget guess,
    required Widget year,
    required Widget location,
    required Widget total,
    required EdgeInsets padding,
  }) {
    return Container(
      decoration: _topBorder,
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const SizedBox(width: _edge),
          SizedBox(width: thumbWidth, child: photo),
          const SizedBox(width: AppSpacing.s16),
          Expanded(flex: 5, child: answer),
          const SizedBox(width: AppSpacing.s16),
          Expanded(flex: 5, child: guess),
          SizedBox(
            width: _numberWidth,
            child: Align(alignment: Alignment.centerRight, child: year),
          ),
          SizedBox(
            width: _numberWidth,
            child: Align(alignment: Alignment.centerRight, child: location),
          ),
          SizedBox(
            width: _totalWidth,
            child: Align(alignment: Alignment.centerRight, child: total),
          ),
          const SizedBox(width: _edge),
        ],
      ),
    );
  }

  Widget _headRow() {
    Widget h(String text, {TextAlign align = TextAlign.start}) => Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: align,
      style: _head,
    );
    return _cells(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s10),
      photo: h(labels.photo),
      answer: h(labels.answer),
      guess: h(labels.guess),
      year: h(labels.year, align: TextAlign.end),
      location: h(labels.location, align: TextAlign.end),
      total: h(labels.total, align: TextAlign.end),
    );
  }

  Widget _row(int index, RoundsTableRow r) {
    final story = r.story;
    final cells = _rowCells(r);
    if (story == null) return cells;
    final open = _open.contains(index);
    return Column(
      key: ValueKey('rounds-row-$index'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        cells,
        Padding(
          padding: const EdgeInsets.only(
            left: _edge + thumbWidth + AppSpacing.s16 - AppSpacing.s6,
          ),
          child: Align(
            alignment: Alignment.centerLeft,
            child: _StoryToggle(
              key: ValueKey('story-toggle-$index'),
              label: (open ? labels.storyHide : labels.storyShow) ?? '',
              open: open,
              onTap: () => setState(() {
                if (!_open.remove(index)) _open.add(index);
              }),
            ),
          ),
        ),
        if (open)
          Padding(
            key: ValueKey('rounds-story-$index'),
            padding: const EdgeInsets.fromLTRB(
              _edge,
              AppSpacing.s4,
              _edge,
              AppSpacing.s16,
            ),
            child: story,
          ),
      ],
    );
  }

  Widget _rowCells(RoundsTableRow r) {
    final number = AppTextStyles.body.copyWith(
      fontFeatures: _tabular,
      color: AppColors.textPrimary,
    );
    return Semantics(
      container: true,
      label: r.semanticLabel,
      excludeSemantics: true,
      child: _cells(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.s12),
        photo: _Thumb(provider: r.thumb),
        answer: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            PlaceYearText(
              place: r.answerTitle,
              years: r.answerYears,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w600),
            ),
            Text(
              r.kindLabel,
              style: AppTextStyles.caption.copyWith(color: AppColors.textMuted),
            ),
          ],
        ),
        guess: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              r.guessMain,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.body.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            if (r.guessDetail != null)
              Text(
                r.guessDetail!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.caption.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
          ],
        ),
        year: Text(r.yearScore, style: number),
        location: Text(r.locationScore, style: number),
        total: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(r.total, style: number.copyWith(fontWeight: FontWeight.w700)),
            if (r.penalty != null)
              Text(
                r.penalty!,
                style: AppTextStyles.caption.copyWith(
                  fontFeatures: _tabular,
                  color: AppColors.textMuted,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// "Show story" / "Hide story" under a row (44 px tall, keyboard focus ring,
/// expanded state for screen readers).
class _StoryToggle extends StatelessWidget {
  const _StoryToggle({
    super.key,
    required this.label,
    required this.open,
    required this.onTap,
  });

  final String label;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      expanded: open,
      child: InteractiveSurface(
        semanticLabel: label,
        onTap: onTap,
        radius: AppRadius.small,
        focusRingInset: const EdgeInsets.symmetric(vertical: 10),
        builder: (context, hovered) => Padding(
          padding: const EdgeInsets.symmetric(
            vertical: AppSpacing.s12,
            horizontal: AppSpacing.s6,
          ),
          child: Text(
            label,
            style: AppTextStyles.bodySmall.copyWith(
              fontWeight: FontWeight.w600,
              color: hovered ? AppColors.textPrimary : AppColors.accentText,
            ),
          ),
        ),
      ),
    );
  }
}

/// 88x58 photo with a skeleton while loading and when it fails.
class _Thumb extends StatelessWidget {
  const _Thumb({required this.provider});

  final ImageProvider? provider;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: RoundsTable.thumbWidth,
      height: RoundsTable.thumbHeight,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.small),
        border: Border.all(
          width: AppSizes.borderWidth,
          color: AppColors.border,
        ),
      ),
      child: provider == null
          ? const SkeletonBox()
          : Image(
              image: provider!,
              fit: BoxFit.cover,
              frameBuilder: (context, child, frame, sync) =>
                  frame == null && !sync ? const SkeletonBox() : child,
              errorBuilder: (context, error, stack) => const SkeletonBox(),
            ),
    );
  }
}
