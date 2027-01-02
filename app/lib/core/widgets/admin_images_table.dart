import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'admin_check_cell.dart';
import 'app_button.dart';
import 'pool_badge.dart';
import 'skeleton_box.dart';

enum AdminRowStatus { draft, review, published }

/// One row of the admin image table, all texts ready (A8.2b). Answer data
/// (coordinates, prompts, place names) is deliberately not part of it; the
/// licence is shown because it is attribution, not part of the answer.
class AdminImageRow {
  const AdminImageRow({
    required this.id,
    required this.thumb,
    required this.title,
    required this.shortId,
    required this.isAi,
    required this.kindLabel,
    required this.years,
    required this.country,
    required this.era,
    required this.license,
    required this.status,
    required this.statusLabel,
    required this.semanticLabel,
    this.deletable = false,
  });

  /// Full image id (passed to [AdminImagesTable.onOpen]).
  final String id;

  /// Small photo; null shows the skeleton only.
  final ImageProvider? thumb;

  /// Internal title (admin only, never shown to players).
  final String title;

  /// First characters of the image id.
  final String shortId;
  final bool isAi;
  final String kindLabel;

  /// "MS 1903 – MS 1907", or "Cevap yok".
  final String years;

  /// Two-letter country code.
  final String country;

  /// "19. yüzyıl".
  final String era;

  /// Licence text, or a dash.
  final String license;
  final AdminRowStatus status;
  final String statusLabel;
  final String semanticLabel;

  /// A8.5: a draft that may be selected for deletion (draft status, not
  /// archived). The server decides again (publish history, rounds).
  final bool deletable;
}

/// Row selection of the table (A8.5): a checkbox column in front of the
/// image column. Rows that are not [AdminImageRow.deletable] get an empty cell
/// of the same width.
class AdminImagesTableSelection {
  const AdminImagesTableSelection({
    required this.selected,
    this.enabled = true,
    required this.onToggle,
    required this.onToggleAll,
    required this.selectAllLabel,
    required this.rowLabel,
  });

  /// Ids of the selected rows.
  final Set<String> selected;

  /// false while a run works on the selection: the boxes are locked.
  final bool enabled;
  final ValueChanged<String> onToggle;

  /// Selects every deletable row of the page, or clears them when all are
  /// selected already.
  final VoidCallback onToggleAll;
  final String selectAllLabel;

  /// Screen reader label of a row checkbox (gets the row title).
  final String Function(String title) rowLabel;
}

class AdminImagesTableLabels {
  const AdminImagesTableLabels({
    required this.image,
    required this.kind,
    required this.years,
    required this.country,
    required this.era,
    required this.license,
    required this.status,
    required this.edit,
  });

  final String image;
  final String kind;
  final String years;
  final String country;
  final String era;
  final String license;
  final String status;

  /// Label of the edit button.
  final String edit;
}

/// Admin image table (A8.2b): image | kind | year range | country | era |
/// licence | status | edit. Scrolls sideways below
/// [AppSizes.adminTableMinWidth].
class AdminImagesTable extends StatelessWidget {
  const AdminImagesTable({
    super.key,
    required this.labels,
    required this.rows,
    required this.onOpen,
    this.selection,
  });

  static const double _edge = AppSpacing.s16;
  static const double _gap = AppSpacing.s8;
  static const double _kindWidth = 72;
  static const double _yearsWidth = 116;
  static const double _countryWidth = 44;
  static const double _eraWidth = 92;
  static const double _licenseWidth = 68;
  static const double _statusWidth = 92;
  static const double _editWidth = 100;

  final AdminImagesTableLabels labels;
  final List<AdminImageRow> rows;

  /// Opens one image (row click and the edit button).
  final ValueChanged<String> onOpen;

  /// Null = no checkbox column.
  final AdminImagesTableSelection? selection;

  Widget _cells({
    required Widget image,
    required Widget kind,
    required Widget years,
    required Widget country,
    required Widget era,
    required Widget license,
    required Widget status,
    required Widget edit,
    Widget? select,
    bool dataExcluded = false,
  }) {
    Widget x(Widget w) => dataExcluded ? ExcludeSemantics(child: w) : w;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const SizedBox(width: _edge),
        ?select,
        Expanded(child: x(image)),
        const SizedBox(width: _gap),
        SizedBox(
          width: _kindWidth,
          child: Align(alignment: Alignment.centerLeft, child: x(kind)),
        ),
        const SizedBox(width: _gap),
        SizedBox(width: _yearsWidth, child: x(years)),
        const SizedBox(width: _gap),
        SizedBox(width: _countryWidth, child: x(country)),
        const SizedBox(width: _gap),
        SizedBox(width: _eraWidth, child: x(era)),
        const SizedBox(width: _gap),
        SizedBox(width: _licenseWidth, child: x(license)),
        const SizedBox(width: _gap),
        SizedBox(
          width: _statusWidth,
          child: Align(alignment: Alignment.centerLeft, child: x(status)),
        ),
        const SizedBox(width: _gap),
        SizedBox(
          width: _editWidth,
          child: Align(alignment: Alignment.centerRight, child: edit),
        ),
        const SizedBox(width: _edge),
      ],
    );
  }

  static final TextStyle _cell = AppTextStyles.bodySmall.copyWith(
    color: AppColors.textSecondary,
  );

  /// "1903–1907", "MÖ 20 – MS 15" (A12.3): never split; scaled down in a
  /// very narrow column instead.
  Widget _yearRange(String text) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: AlignmentDirectional.centerStart,
    child: Text(
      text,
      maxLines: 1,
      softWrap: false,
      style: _cell.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
    ),
  );

  Widget _text(String text, {bool tabular = false}) => Text(
    text,
    maxLines: 2,
    overflow: TextOverflow.ellipsis,
    style: tabular
        ? _cell.copyWith(fontFeatures: const [FontFeature.tabularFigures()])
        : _cell,
  );

  @override
  Widget build(BuildContext context) {
    final turkish = Localizations.localeOf(context).languageCode == 'tr';
    // Dart's toUpperCase knows nothing about the Turkish dotted / dotless i.
    String upper(String text) => turkish
        ? text.replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase()
        : text.toUpperCase();
    Widget head(String text) => Text(
      upper(text),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTextStyles.adminTableHead,
    );
    final sel = selection;
    final deletable = [
      for (final r in rows)
        if (r.deletable) r.id,
    ];
    final allSelected =
        sel != null &&
        deletable.isNotEmpty &&
        deletable.every(sel.selected.contains);
    final table = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.s12),
          child: _cells(
            image: head(labels.image),
            kind: head(labels.kind),
            years: head(labels.years),
            country: head(labels.country),
            era: head(labels.era),
            license: head(labels.license),
            status: head(labels.status),
            edit: const SizedBox.shrink(),
            select: sel == null
                ? null
                : AdminCheckCell(
                    value: allSelected,
                    onTap: sel.onToggleAll,
                    label: sel.selectAllLabel,
                    enabled: sel.enabled,
                  ),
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
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onOpen(r.id),
                child: _cells(
                  dataExcluded: true,
                  select: sel == null
                      ? null
                      : AdminCheckCell(
                          value: sel.selected.contains(r.id),
                          onTap: r.deletable ? () => sel.onToggle(r.id) : null,
                          label: sel.rowLabel(r.title),
                          enabled: sel.enabled,
                        ),
                  image: Row(
                    children: [
                      _Thumb(provider: r.thumb),
                      const SizedBox(width: AppSpacing.s10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              r.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.bodySmall.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              r.shortId,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.caption.copyWith(
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  kind: r.isAi
                      ? PoolBadge.kindAi(label: r.kindLabel)
                      : PoolBadge.kindReal(label: r.kindLabel),
                  years: _yearRange(r.years),
                  country: _text(r.country),
                  era: _text(r.era),
                  license: _text(r.license),
                  status: switch (r.status) {
                    AdminRowStatus.published => PoolBadge.published(
                      label: r.statusLabel,
                    ),
                    AdminRowStatus.review => PoolBadge.review(
                      label: r.statusLabel,
                    ),
                    AdminRowStatus.draft => PoolBadge.draft(
                      label: r.statusLabel,
                    ),
                  },
                  edit: AppButton(
                    label: labels.edit,
                    semanticLabel: '${labels.edit}: ${r.title}',
                    variant: AppButtonVariant.secondary,
                    size: AppButtonSize.small,
                    onPressed: () => onOpen(r.id),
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
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          width: AppSizes.borderWidth,
          color: AppColors.border,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final minWidth =
              AppSizes.adminTableMinWidth +
              (sel == null ? 0 : AdminCheckCell.width);
          if (constraints.maxWidth >= minWidth) return table;
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(width: minWidth, child: table),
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
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => const SkeletonBox(),
              loadingBuilder: (_, child, progress) =>
                  progress == null ? child : const SkeletonBox(),
            ),
    );
  }
}
