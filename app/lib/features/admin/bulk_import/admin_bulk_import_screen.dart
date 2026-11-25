import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/admin_breadcrumb.dart';
import '../../../core/widgets/admin_bulk_table.dart';
import '../../../core/widgets/admin_notice.dart';
import '../../../core/widgets/admin_progress_bar.dart';
import '../../../core/widgets/admin_scaffold.dart';
import '../../../core/widgets/admin_section_card.dart';
import '../../../core/widgets/admin_unsaved_dialog.dart';
import '../../../core/widgets/app_button.dart';
import '../../../l10n/admin_bulk_l10n.dart';
import '../../../l10n/app_localizations.dart';
import '../admin_shell.dart';
import 'bulk_controller.dart';
import 'bulk_models.dart';

/// `/admin/gorsel/toplu` (A8.4): add many images as DRAFTS from one CSV file
/// and the image files. Choose, check the preview, then the rows are added
/// one after another through the same pipeline as the single image form.
/// Publishing stays a per-image action in the form.
class AdminBulkImportScreen extends ConsumerStatefulWidget {
  const AdminBulkImportScreen({super.key});

  @override
  ConsumerState<AdminBulkImportScreen> createState() =>
      _AdminBulkImportScreenState();
}

class _AdminBulkImportScreenState extends ConsumerState<AdminBulkImportScreen> {
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(bulkImportControllerProvider.notifier).scanPool();
      }
    });
  }

  Future<bool> _confirmLeave() {
    final l = AppLocalizations.of(context);
    return showAdminUnsavedDialog(
      context,
      title: l.adminBulkLeaveTitle,
      body: l.adminBulkLeaveBody,
      leaveLabel: l.adminBulkLeave,
      stayLabel: l.adminBulkStay,
    );
  }

  Future<void> _go(String location) async {
    final running = ref.read(bulkImportControllerProvider).running;
    if (running) {
      if (!await _confirmLeave() || !mounted) return;
      ref.read(bulkImportControllerProvider.notifier).cancel();
      setState(() => _leaving = true);
    }
    if (mounted) context.go(location);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final s = ref.watch(bulkImportControllerProvider);
    return PopScope(
      canPop: !s.running || _leaving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmLeave() && context.mounted) {
          ref.read(bulkImportControllerProvider.notifier).cancel();
          setState(() => _leaving = true);
          context.go(AppRoutes.admin);
        }
      },
      child: AdminScaffold(
        sidebar: (horizontal) =>
            adminSidebarFor(l, horizontal: horizontal, go: _go),
        above: AdminBreadcrumb(
          label: l.adminFormBreadcrumbLabel,
          crumbs: [
            AdminCrumb(
              label: l.adminNavImages,
              onTap: () => _go(AppRoutes.admin),
            ),
            AdminCrumb(label: l.adminBulkBreadcrumb),
          ],
        ),
        title: l.adminBulkTitle,
        child: _Body(state: s),
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.state});

  final BulkState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final c = ref.read(bulkImportControllerProvider.notifier);
    final s = state;
    final busy = s.running;

    final notices = <Widget>[
      if (s.loadFailed) AdminNotice(message: l.adminBulkLoadFailed),
      for (final p in s.fileProblems)
        AdminNotice(message: l.bulkProblemText(p)),
      if (s.unknownColumns.isNotEmpty)
        AdminNotice(
          isError: false,
          message: l.adminBulkUnknownColumns(s.unknownColumns.join(', ')),
        ),
      if (s.files.isNotEmpty && s.rows.isNotEmpty && s.unusedFiles.isNotEmpty)
        AdminNotice(
          isError: false,
          message: l.adminBulkUnusedFiles(
            s.unusedFiles.length,
            s.unusedFiles.take(5).join(', ') +
                (s.unusedFiles.length > 5 ? ', …' : ''),
          ),
        ),
      if (s.poolScan == PoolScan.loading)
        AdminNotice(isError: false, message: l.adminBulkPoolLoading),
      if (s.poolScan == PoolScan.partial)
        AdminNotice(isError: false, message: l.adminBulkPoolPartial),
      if (s.poolScan == PoolScan.failed)
        AdminNotice(isError: false, message: l.adminBulkPoolFailed),
      if (s.measuring)
        AdminNotice(isError: false, message: l.adminBulkMeasuring),
      if (s.shareFailed) AdminNotice(message: l.adminBulkSaveFailed),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminSectionCard(
          title: l.adminBulkTitle,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l.adminBulkIntro,
                style: AppTextStyles.body.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.s8),
              Text(
                l.adminBulkHelp,
                style: AppTextStyles.bodySmall.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: AppSpacing.s4),
              Text(
                l.adminFormTimeDescription,
                style: AppTextStyles.bodySmall.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: AppSpacing.s16),
              Wrap(
                spacing: AppSpacing.s24,
                runSpacing: AppSpacing.s16,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _Step(
                    title: l.adminBulkStepCsv,
                    button: AppButton(
                      label: l.adminBulkPickCsv,
                      variant: AppButtonVariant.secondary,
                      leadingIcon: LucideIcons.fileSpreadsheet,
                      onPressed: busy ? null : c.pickCsv,
                    ),
                    caption: s.csvName == null
                        ? null
                        : l.adminBulkCsvChosen(s.csvName!),
                  ),
                  _Step(
                    title: l.adminBulkStepFiles,
                    button: AppButton(
                      label: l.adminBulkPickFiles,
                      variant: AppButtonVariant.secondary,
                      leadingIcon: LucideIcons.images,
                      onPressed: busy ? null : c.pickImages,
                    ),
                    caption: s.files.isEmpty
                        ? null
                        : l.adminBulkFilesChosen(s.files.length),
                  ),
                  AppButton(
                    label: l.adminBulkTemplate,
                    variant: AppButtonVariant.text,
                    leadingIcon: LucideIcons.download,
                    onPressed: c.downloadTemplate,
                  ),
                ],
              ),
            ],
          ),
        ),
        for (final n in notices) ...[const SizedBox(height: AppSpacing.s12), n],
        if (s.rows.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.s20),
          _Preview(state: s),
        ],
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.title, required this.button, this.caption});

  final String title;
  final Widget button;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: AppTextStyles.bodySmall.copyWith(
            color: AppColors.textMuted,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: AppSpacing.s8),
        button,
        if (caption != null) ...[
          const SizedBox(height: AppSpacing.s8),
          Text(
            caption!,
            style: AppTextStyles.bodySmall.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ],
    );
  }
}

class _Preview extends ConsumerWidget {
  const _Preview({required this.state});

  final BulkState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final c = ref.read(bulkImportControllerProvider.notifier);
    final s = state;

    var ready = 0;
    var warnings = 0;
    var errors = 0;
    for (final r in s.rows) {
      if (r.run == BulkRun.done) continue;
      switch (r.status) {
        case BulkRowStatus.ready:
          ready++;
        case BulkRowStatus.warning:
          warnings++;
        case BulkRowStatus.error:
          errors++;
      }
    }

    final selectable = s.selectable;
    final allSelected =
        selectable.isNotEmpty && selectable.every((r) => r.selected);
    final selectedCount = s.selected.length;

    String sizeText(BulkRow r) =>
        r.size == null ? '' : '${r.size!.width} × ${r.size!.height}';

    final views = [
      for (final r in s.rows)
        _view(context, l, r, locked: s.running, onToggle: c.toggle),
    ];

    final finished = s.phase == BulkPhase.finished;
    final hasRun = s.rows.any(
      (r) => r.run == BulkRun.done || r.run == BulkRun.failed,
    );
    String? stopText;
    if (s.stopCode == 'too_many_uploads') stopText = l.adminBulkStopLimit;
    if (s.stopCode != null && s.stopCode != 'too_many_uploads') {
      stopText = l.adminBulkStopAuth;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            l.adminBulkSummary(ready, warnings, errors),
            style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
          ),
        ),
        const SizedBox(height: AppSpacing.s12),
        AdminBulkTable(
          labels: AdminBulkTableLabels(
            row: l.adminBulkColRow,
            file: l.adminBulkColFile,
            title: l.adminBulkColTitle,
            status: l.adminBulkColStatus,
            details: l.adminBulkColDetails,
            selectAll: l.adminBulkSelectAll,
            allSelected: allSelected,
            onToggleAll: s.running || selectable.isEmpty ? null : c.toggleAll,
          ),
          rows: [
            for (var i = 0; i < views.length; i++)
              _withSize(views[i], sizeText(s.rows[i])),
          ],
        ),
        const SizedBox(height: AppSpacing.s16),
        if (s.running) ...[
          AdminProgressBar(
            value: s.runTotal == 0 ? 0 : s.runProcessed / s.runTotal,
            semanticLabel: l.adminBulkProgressLabel,
          ),
          const SizedBox(height: AppSpacing.s8),
          Text(
            s.cancelRequested
                ? l.adminBulkCancelling
                : l.adminBulkProgress(s.runProcessed, s.runTotal),
            style: AppTextStyles.bodySmall.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.s12),
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton(
              label: l.adminBulkCancel,
              variant: AppButtonVariant.secondary,
              size: AppButtonSize.cta,
              onPressed: s.cancelRequested ? null : c.cancel,
            ),
          ),
        ] else ...[
          if (finished) ...[
            AdminNotice(
              isError: s.failedCount > 0 || stopText != null,
              message: [
                l.adminBulkFinished(s.doneCount, s.failedCount),
                ?stopText,
              ].join(' '),
            ),
            const SizedBox(height: AppSpacing.s12),
          ],
          Wrap(
            spacing: AppSpacing.s12,
            runSpacing: AppSpacing.s12,
            children: [
              AppButton(
                label: l.adminBulkStart(selectedCount),
                size: AppButtonSize.cta,
                leadingIcon: LucideIcons.upload,
                leadingIconColor: AppColors.onAccent,
                onPressed: s.canStart ? c.start : null,
              ),
              if (hasRun)
                AppButton(
                  label: l.adminBulkReport,
                  variant: AppButtonVariant.secondary,
                  size: AppButtonSize.cta,
                  leadingIcon: LucideIcons.fileDown,
                  onPressed: c.downloadReport,
                ),
            ],
          ),
        ],
      ],
    );
  }

  AdminBulkRowView _withSize(AdminBulkRowView v, String size) =>
      AdminBulkRowView(
        number: v.number,
        file: v.file,
        title: v.title,
        statusLabel: v.statusLabel,
        tone: v.tone,
        semanticLabel: v.semanticLabel,
        size: size,
        messages: v.messages,
        selected: v.selected,
        onToggle: v.onToggle,
        linkLabel: v.linkLabel,
        onOpen: v.onOpen,
      );

  AdminBulkRowView _view(
    BuildContext context,
    AppLocalizations l,
    BulkRow r, {
    required bool locked,
    required void Function(int number) onToggle,
  }) {
    final String label;
    final AdminBulkTone tone;
    switch (r.run) {
      case BulkRun.done:
        label = l.adminBulkStatusAdded;
        tone = AdminBulkTone.done;
      case BulkRun.failed:
        label = l.adminBulkStatusFailed;
        tone = AdminBulkTone.failed;
      case BulkRun.running:
        label = l.adminBulkStatusRunning;
        tone = AdminBulkTone.running;
      case BulkRun.pending:
      case BulkRun.skipped:
        switch (r.status) {
          case BulkRowStatus.ready:
            label = l.adminBulkStatusReady;
            tone = AdminBulkTone.ready;
          case BulkRowStatus.warning:
            label = l.adminBulkStatusWarning;
            tone = AdminBulkTone.warning;
          case BulkRowStatus.error:
            label = l.adminBulkStatusError;
            tone = AdminBulkTone.error;
        }
    }
    final messages = <AdminBulkMessage>[
      if (r.run == BulkRun.failed && r.failure != null)
        AdminBulkMessage(l.bulkFailureText(r.failure!), isError: true),
      if (r.orphan) AdminBulkMessage(l.adminBulkOrphan, isError: true),
      if (r.run != BulkRun.done) ...[
        for (final i in r.errors)
          AdminBulkMessage(l.bulkIssueText(i), isError: true),
        for (final i in r.warnings) AdminBulkMessage(l.bulkIssueText(i)),
      ],
    ];
    final id = r.imageId;
    return AdminBulkRowView(
      number: r.number,
      file: r.fileName,
      title: r.draft.values.title.trim(),
      statusLabel: label,
      tone: tone,
      semanticLabel: '${l.adminBulkColRow} ${r.number}, ${r.fileName}, $label',
      messages: messages,
      selected: r.selected,
      onToggle: !locked && r.selectable ? () => onToggle(r.number) : null,
      linkLabel: id == null ? null : l.adminBulkOpenImage,
      onOpen: id == null ? null : () => context.go(AppRoutes.adminImage(id)),
    );
  }
}
