import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'image_kind_badge.dart';
import 'skeleton_box.dart';
import 'status_badge.dart';

/// One row of the admin image table, all texts ready (A8.1b). Answer data
/// (coordinates, prompts) is deliberately not part of it.
class AdminImageRow {
  const AdminImageRow({
    required this.thumb,
    required this.title,
    required this.kind,
    required this.kindLabel,
    required this.statusLabel,
    required this.statusVariant,
    required this.place,
    required this.years,
    required this.hints,
    required this.semanticLabel,
  });

  /// Small photo; null shows the skeleton only.
  final ImageProvider? thumb;
  final String title;
  final ImageKind kind;
  final String kindLabel;
  final String statusLabel;
  final StatusBadgeVariant statusVariant;

  /// "19. yüzyıl · Türkiye".
  final String place;

  /// "MS 1903 – MS 1907", or "Cevap yok".
  final String years;
  final String hints;
  final String semanticLabel;
}

class AdminImagesTableLabels {
  const AdminImagesTableLabels({
    required this.image,
    required this.title,
    required this.kind,
    required this.status,
    required this.place,
    required this.years,
    required this.hints,
  });

  final String image;
  final String title;
  final String kind;
  final String status;
  final String place;
  final String years;
  final String hints;
}

/// Simple admin table (A8.1b); A8.2 replaces it with the real list design.
/// Scrolls sideways below [minTableWidth].
class AdminImagesTable extends StatelessWidget {
  const AdminImagesTable({super.key, required this.labels, required this.rows});

  static const double minTableWidth = 900;
  static const double _edge = AppSpacing.s20;
  static const double _kindWidth = 150;
  static const double _statusWidth = 110;
  static const double _yearsWidth = 170;
  static const double _hintsWidth = 64;

  final AdminImagesTableLabels labels;
  final List<AdminImageRow> rows;

  static final TextStyle _head = AppTextStyles.caption.copyWith(
    fontWeight: FontWeight.w600,
    letterSpacing: 0.5,
    color: AppColors.textMuted,
  );

  Widget _cells({
    required Widget photo,
    required Widget title,
    required Widget kind,
    required Widget status,
    required Widget place,
    required Widget years,
    required Widget hints,
  }) => Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      const SizedBox(width: _edge),
      SizedBox(width: AppSizes.adminThumbWidth, child: photo),
      const SizedBox(width: AppSpacing.s16),
      Expanded(flex: 4, child: title),
      const SizedBox(width: AppSpacing.s12),
      // A long translation shrinks the badge instead of overflowing.
      SizedBox(
        width: _kindWidth,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: kind,
        ),
      ),
      SizedBox(
        width: _statusWidth,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: status,
        ),
      ),
      Expanded(flex: 3, child: place),
      SizedBox(width: _yearsWidth, child: years),
      SizedBox(
        width: _hintsWidth,
        child: Align(alignment: Alignment.centerRight, child: hints),
      ),
      const SizedBox(width: _edge),
    ],
  );

  @override
  Widget build(BuildContext context) {
    Widget head(String text) => Text(text.toUpperCase(), style: _head);
    final table = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.s12),
          child: _cells(
            photo: head(labels.image),
            title: head(labels.title),
            kind: head(labels.kind),
            status: head(labels.status),
            place: head(labels.place),
            years: head(labels.years),
            hints: head(labels.hints),
          ),
        ),
        for (final r in rows)
          Container(
            decoration: const BoxDecoration(
              border: Border(
                top: BorderSide(
                  width: AppSizes.borderWidth,
                  color: AppColors.border,
                ),
              ),
            ),
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.s10),
            child: Semantics(
              container: true,
              label: r.semanticLabel,
              excludeSemantics: true,
              child: _cells(
                photo: _Thumb(provider: r.thumb),
                title: Text(
                  r.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.body.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                kind: ImageKindBadge(kind: r.kind, label: r.kindLabel),
                status: StatusBadge(
                  label: r.statusLabel,
                  variant: r.statusVariant,
                ),
                place: Text(
                  r.place,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                years: Text(
                  r.years,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                hints: Text(
                  r.hints,
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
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
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= minTableWidth) return table;
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(width: minTableWidth, child: table),
          );
        },
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.provider});

  final ImageProvider? provider;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: AppSizes.adminThumbWidth,
      height: AppSizes.adminThumbHeight,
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
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => const SkeletonBox(),
              loadingBuilder: (_, child, progress) =>
                  progress == null ? child : const SkeletonBox(),
            ),
    );
  }
}
