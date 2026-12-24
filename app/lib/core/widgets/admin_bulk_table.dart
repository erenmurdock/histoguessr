import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'interactive_surface.dart';

/// How a row of the bulk import table is coloured.
enum AdminBulkTone { ready, warning, error, running, done, failed }

/// One finding line of a row.
class AdminBulkMessage {
  const AdminBulkMessage(this.text, {this.isError = false});

  final String text;
  final bool isError;
}

/// One row of [AdminBulkTable] with every text ready (A8.4). It carries no
/// answer values: only file names, the internal title, sizes and findings.
class AdminBulkRowView {
  const AdminBulkRowView({
    required this.number,
    required this.file,
    required this.title,
    required this.statusLabel,
    required this.tone,
    required this.semanticLabel,
    this.size = '',
    this.messages = const [],
    this.selected = false,
    this.onToggle,
    this.linkLabel,
    this.onOpen,
  });

  final int number;
  final String file;
  final String title;
  final String statusLabel;
  final AdminBulkTone tone;
  final String semanticLabel;

  /// "1600 × 1066" or empty.
  final String size;
  final List<AdminBulkMessage> messages;
  final bool selected;

  /// Null = the row cannot be selected.
  final VoidCallback? onToggle;

  /// A link after a successful add ("Open").
  final String? linkLabel;
  final VoidCallback? onOpen;
}

class AdminBulkTableLabels {
  const AdminBulkTableLabels({
    required this.row,
    required this.file,
    required this.title,
    required this.status,
    required this.details,
    required this.selectAll,
    required this.allSelected,
    this.onToggleAll,
  });

  final String row;
  final String file;
  final String title;
  final String status;
  final String details;

  /// Label of the header checkbox.
  final String selectAll;
  final bool allSelected;

  /// Null = the header checkbox is not shown.
  final VoidCallback? onToggleAll;
}

/// Preview and result table of the bulk import (A8.4): select | row | file |
/// title | status | details. Scrolls sideways below [_minWidth].
class AdminBulkTable extends StatelessWidget {
  const AdminBulkTable({super.key, required this.labels, required this.rows});

  static const double _minWidth = 880;
  static const double _edge = AppSpacing.s12;
  static const double _gap = AppSpacing.s8;
  static const double _selectWidth = AppSizes.minTouchTarget;
  static const double _numberWidth = 56;
  static const double _fileWidth = 170;
  static const double _titleWidth = 170;
  static const double _statusWidth = 110;

  final AdminBulkTableLabels labels;
  final List<AdminBulkRowView> rows;

  static final TextStyle _cell = AppTextStyles.bodySmall.copyWith(
    color: AppColors.textSecondary,
  );

  Widget _check({
    required bool value,
    required VoidCallback? onTap,
    required String label,
  }) {
    return SizedBox(
      width: _selectWidth,
      child: InteractiveSurface(
        semanticLabel: label,
        toggled: onTap == null ? null : value,
        radius: AppRadius.small,
        onTap: onTap,
        builder: (context, hovered) => SizedBox(
          width: _selectWidth,
          height: AppSizes.minTouchTarget,
          child: Center(
            child: onTap == null
                ? const SizedBox.shrink()
                : Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: value ? AppColors.accent : AppColors.surface,
                      borderRadius: BorderRadius.circular(AppRadius.small),
                      border: Border.all(
                        color: value || hovered
                            ? AppColors.accentText
                            : AppColors.borderStrong,
                      ),
                    ),
                    child: value
                        ? const Icon(
                            LucideIcons.check,
                            size: 14,
                            color: AppColors.onAccent,
                          )
                        : null,
                  ),
          ),
        ),
      ),
    );
  }

  Color _toneColor(AdminBulkTone t) => switch (t) {
    AdminBulkTone.ready || AdminBulkTone.done => AppColors.success,
    AdminBulkTone.warning || AdminBulkTone.running => AppColors.accentText,
    AdminBulkTone.error || AdminBulkTone.failed => AppColors.danger,
  };

  Widget _pill(String label, AdminBulkTone tone) {
    final color = _toneColor(tone);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s10,
        vertical: AppSpacing.s4,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.small),
        border: Border.all(width: AppSizes.borderWidth, color: color),
      ),
      child: Text(
        label,
        style: AppTextStyles.caption.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _head(String text) => Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: AppTextStyles.adminTableHead,
  );

  @override
  Widget build(BuildContext context) {
    final turkish = Localizations.localeOf(context).languageCode == 'tr';
    String upper(String text) => turkish
        ? text.replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase()
        : text.toUpperCase();

    final table = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: _edge),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _check(
                value: labels.allSelected,
                onTap: labels.onToggleAll,
                label: labels.selectAll,
              ),
              SizedBox(width: _numberWidth, child: _head(upper(labels.row))),
              const SizedBox(width: _gap),
              SizedBox(width: _fileWidth, child: _head(upper(labels.file))),
              const SizedBox(width: _gap),
              SizedBox(width: _titleWidth, child: _head(upper(labels.title))),
              const SizedBox(width: _gap),
              SizedBox(width: _statusWidth, child: _head(upper(labels.status))),
              const SizedBox(width: _gap),
              Expanded(child: _head(upper(labels.details))),
            ],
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
            padding: const EdgeInsets.symmetric(
              horizontal: _edge,
              vertical: AppSpacing.s8,
            ),
            child: Semantics(
              container: true,
              label: r.semanticLabel,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _check(
                    value: r.selected,
                    onTap: r.onToggle,
                    label: '${labels.row} ${r.number}',
                  ),
                  ExcludeSemantics(
                    child: SizedBox(
                      width: _numberWidth,
                      child: Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.s12),
                        child: Text('${r.number}', style: _cell),
                      ),
                    ),
                  ),
                  const SizedBox(width: _gap),
                  ExcludeSemantics(
                    child: SizedBox(
                      width: _fileWidth,
                      child: Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.s12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              r.file,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: _cell.copyWith(
                                color: AppColors.textPrimary,
                              ),
                            ),
                            if (r.size.isNotEmpty)
                              Text(
                                r.size,
                                style: AppTextStyles.caption.copyWith(
                                  color: AppColors.textMuted,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: _gap),
                  ExcludeSemantics(
                    child: SizedBox(
                      width: _titleWidth,
                      child: Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.s12),
                        child: Text(
                          r.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: _cell,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: _gap),
                  ExcludeSemantics(
                    child: SizedBox(
                      width: _statusWidth,
                      child: Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.s10),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: _pill(r.statusLabel, r.tone),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: _gap),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.s12),
                      child: ExcludeSemantics(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final m in r.messages)
                              Padding(
                                padding: const EdgeInsets.only(
                                  bottom: AppSpacing.s4,
                                ),
                                child: Text(
                                  m.text,
                                  style: _cell.copyWith(
                                    color: m.isError
                                        ? AppColors.danger
                                        : AppColors.textSecondary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (r.linkLabel != null && r.onOpen != null)
                    InteractiveSurface(
                      semanticLabel: r.linkLabel!,
                      role: SurfaceRole.link,
                      radius: AppRadius.small,
                      onTap: r.onOpen,
                      builder: (context, hovered) => ConstrainedBox(
                        constraints: const BoxConstraints(
                          minHeight: AppSizes.minTouchTarget,
                          minWidth: AppSizes.minTouchTarget,
                        ),
                        child: Center(
                          child: Text(
                            r.linkLabel!,
                            style: AppTextStyles.bodySmall.copyWith(
                              color: AppColors.accentText,
                              decoration: TextDecoration.underline,
                              decorationColor: AppColors.accentText,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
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
          if (constraints.maxWidth >= _minWidth) return table;
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(width: _minWidth, child: table),
          );
        },
      ),
    );
  }
}
