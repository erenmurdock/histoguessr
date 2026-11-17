import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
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
  });

  final String title;
  final String photo;
  final String answer;
  final String guess;
  final String year;
  final String location;
  final String total;
}

/// One table row, all texts ready (formatted, translated).
class RoundsTableRow {
  const RoundsTableRow({
    required this.thumb,
    required this.answerTitle,
    required this.kindLabel,
    required this.guessMain,
    required this.guessDetail,
    required this.yearScore,
    required this.locationScore,
    required this.total,
    required this.penalty,
    required this.semanticLabel,
  });

  /// Small photo; null shows the skeleton only.
  final ImageProvider? thumb;

  /// "Galata Koprusu · MS 1905".
  final String answerTitle;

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
}

/// Rounds card of the Game Over screen (A5.5): horizontally scrollable table
/// (at least [minTableWidth] wide).
class RoundsTable extends StatelessWidget {
  const RoundsTable({super.key, required this.labels, required this.rows});

  static const double minTableWidth = 720;
  static const double thumbWidth = 88;
  static const double thumbHeight = 58;
  static const double _edge = AppSpacing.s24;
  static const double _numberWidth = 84;
  static const double _totalWidth = 92;

  final RoundsTableLabels labels;
  final List<RoundsTableRow> rows;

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
        borderRadius: BorderRadius.circular(AppRadius.r18),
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
                    children: [_headRow(), for (final r in rows) _row(r)],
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

  Widget _row(RoundsTableRow r) {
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
            Text(
              r.answerTitle,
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
        borderRadius: BorderRadius.circular(AppRadius.r8),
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
