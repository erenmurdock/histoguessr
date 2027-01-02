import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/app_router.dart';
import '../../core/api/game_error.dart';
import '../../core/api/models/admin_models.dart';
import '../../core/storage/image_variant.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_sizes.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/widgets/admin_images_table.dart';
import '../../core/widgets/admin_notice.dart';
import '../../core/widgets/admin_unsaved_dialog.dart';
import '../../core/widgets/admin_scaffold.dart';
import '../../core/widgets/admin_sidebar.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/admin_search_field.dart';
import '../../core/widgets/pool_stat_card.dart';
import '../../core/widgets/select_chip.dart';
import '../../core/widgets/skeleton_box.dart';
import '../../core/year/year_scale.dart';
import '../../l10n/admin_l10n.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/game_error_l10n.dart';
import '../../l10n/play_setup_l10n.dart';
import '../guess/guess_providers.dart';
import 'admin_providers.dart';
import 'admin_shell.dart';
import 'bulk_publish.dart';
import 'draft_delete.dart';

/// `/admin` (A8.1b, A8.2b): the admin frame with the "Image pool" page:
/// counters, search + status / kind filters and the image table. Shown only
/// behind [AdminGate]; every data call is checked again by the server (admin
/// role + aal2).
class AdminImagesScreen extends ConsumerStatefulWidget {
  const AdminImagesScreen({super.key});

  @override
  ConsumerState<AdminImagesScreen> createState() => _AdminImagesScreenState();
}

class _AdminImagesScreenState extends ConsumerState<AdminImagesScreen> {
  int _offset = 0;

  /// Filter values (null = all).
  String? _status;
  String? _kind;

  /// The trimmed search text the list is asked for (the box may be ahead of
  /// it by the debounce).
  String _query = '';
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;

  /// Ids ticked for publishing (R1) or deletion (A8.5): drafts only, cleared
  /// with every new page, filter or search so a click never touches something
  /// out of sight.
  final Set<String> _selected = {};
  bool _deleting = false;

  /// Result of the last delete (or its error), shown above the table.
  String? _deleteNotice;
  bool _deleteNoticeIsError = false;

  /// R1: a running bulk publish (null = none), and the result of the last one.
  ({int done, int total})? _publishing;
  bool _stopPublishing = false;
  PublishRunResult? _publishResult;

  /// While something runs, the selection, the filters and the page stay put.
  bool get _busy => _deleting || _publishing != null;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(adminSearchDebounce, () {
      final next = text.trim();
      // Applied after the run instead (see [_publishSelected]).
      if (!mounted || _busy || next == _query) return;
      setState(() {
        _query = next;
        _offset = 0;
        _selected.clear();
      });
    });
  }

  /// Text typed while something ran waits until it is over.
  void _applyTypedSearch() {
    final text = _searchController.text;
    if (text.trim() != _query) _onSearchChanged(text);
  }

  void _setStatus(String? value) {
    if (value == _status) return;
    setState(() {
      _status = value;
      _offset = 0;
      _selected.clear();
    });
  }

  void _setKind(String? value) {
    if (value == _kind) return;
    setState(() {
      _kind = value;
      _offset = 0;
      _selected.clear();
    });
  }

  AdminSidebar _sidebar(AppLocalizations l, bool horizontal) => adminSidebarFor(
    l,
    horizontal: horizontal,
    go: (location) => context.go(location),
  );

  /// A server refusal sends the visitor where they belong (the gate would do
  /// the same on the next status read).
  void _onError(Object error) {
    switch (GameError.fromException(error)) {
      case AdminRequired():
        context.go(AppRoutes.home);
      case MfaRequired():
        // Only the status: it shows the new level and the gate sends the
        // admin to the code. Re-fetching the list here would just fail again.
        ref.invalidate(adminStatusProvider);
      default:
        break;
    }
  }

  void _toggle(String id) => _select(() {
    if (!_selected.remove(id)) _selected.add(id);
  });

  /// Changes the selection, unless a run is working on it.
  void _select(VoidCallback change) {
    if (!_busy) setState(change);
  }

  /// Selects every draft row of the page, or clears them all.
  void _toggleAll(List<AdminImageRow> rows) => _select(() {
    final ids = [
      for (final r in rows)
        if (r.deletable) r.id,
    ];
    if (ids.every(_selected.contains)) {
      _selected.removeAll(ids);
    } else {
      _selected.addAll(ids);
    }
  });

  Future<void> _deleteSelected(AppLocalizations l) async {
    if (_busy || _selected.isEmpty) return;
    final ids = _selected.toList();
    final ok = await showAdminConfirmDialog(
      context,
      title: l.adminDeleteConfirmTitle,
      body: l.adminDeleteConfirmBody(ids.length),
      confirmLabel: l.adminDeleteConfirmAction,
      cancelLabel: l.adminFormCancel,
    );
    if (!ok || !mounted || _busy) return;
    setState(() {
      _deleting = true;
      _deleteNotice = null;
      _publishResult = null;
    });
    String? notice;
    var isError = false;
    var clear = false;
    try {
      final result = await deleteDraftImages(
        ProviderScope.containerOf(context, listen: false),
        ids,
      );
      notice = deleteResultMessage(l, result);
      isError = result.deleted.isEmpty;
      clear = true;
    } on Object catch (e) {
      isError = true;
      final error = GameError.fromException(e);
      notice = error is AdminImageError
          ? l.adminImageErrorMessage(error.code)
          : l.messageFor(error);
      if (mounted) _onError(e);
    }
    if (!mounted) return;
    setState(() {
      _deleting = false;
      _deleteNotice = notice;
      _deleteNoticeIsError = isError;
      if (clear) _selected.clear();
    });
    _applyTypedSearch();
  }

  /// R1: publishes the ticked drafts of this page, one after the other.
  Future<void> _publishSelected(
    AppLocalizations l,
    List<AdminImage> items,
  ) async {
    if (_busy || _selected.isEmpty) return;
    final images = [
      for (final i in items)
        if (_selected.contains(i.id)) i,
    ];
    final ok = await showAdminConfirmDialog(
      context,
      title: l.adminPublishConfirmTitle,
      body: l.adminPublishConfirmBody(images.length),
      confirmLabel: l.adminPublishConfirmAction,
      cancelLabel: l.adminFormCancel,
      confirmDanger: false,
    );
    if (!ok || !mounted || _busy) return;
    setState(() {
      _publishing = (done: 0, total: images.length);
      _stopPublishing = false;
      _publishResult = null;
      _deleteNotice = null;
    });
    final result = await publishDraftImages(
      ProviderScope.containerOf(context, listen: false),
      images,
      // Leaving the page stops before the next image.
      shouldStop: () => !mounted || _stopPublishing,
      onProgress: (done) {
        if (!mounted) return;
        setState(() => _publishing = (done: done, total: images.length));
      },
    );
    if (!mounted) return;
    setState(() {
      _publishing = null;
      _publishResult = result;
      _selected
        ..clear()
        ..addAll(result.untried);
    });
    final stop = result.stoppedBy;
    if (stop != null) _onError(stop);
    _applyTypedSearch();
  }

  ImageProvider? _thumb(AdminImage image) {
    try {
      final uri = ref
          .read(imageUrlBuilderProvider)
          .urlFor(image.storageKey, variant: ImageVariant.thumb);
      return ref.read(guessImageProviderProvider)(uri);
    } on Object {
      return null; // bad key or no base address: the skeleton stays
    }
  }

  List<AdminImageRow> _rows(AppLocalizations l, List<AdminImage> items) {
    return [
      for (final i in items)
        () {
          final a = i.answer;
          final years = a == null
              ? l.adminNoAnswer
              : formatYearRange(
                  a.yearMin,
                  a.yearMax,
                  bcLabel: l.eraBc,
                  adLabel: l.eraAd,
                );
          final status = l.adminImageStatus(i.status);
          final kindLabel = l.adminKindFilterLabel(i.kind);
          final era = l.eraName(i.eraId);
          final license = a?.license ?? _noValue;
          final shortId = i.id.length > 8 ? i.id.substring(0, 8) : i.id;
          return AdminImageRow(
            id: i.id,
            thumb: _thumb(i),
            title: i.internalTitle,
            shortId: shortId,
            isAi: i.isAi,
            kindLabel: kindLabel,
            years: years,
            country: i.countryCode,
            era: era,
            license: license,
            status: switch (i.status) {
              'published' => AdminRowStatus.published,
              'review' => AdminRowStatus.review,
              _ => AdminRowStatus.draft,
            },
            statusLabel: status,
            semanticLabel:
                '${i.internalTitle}, ID $shortId, $kindLabel, $years, '
                '${i.countryCode}, $era, $license, $status',
            deletable: i.status == 'draft' && !i.isArchived,
          );
        }(),
    ];
  }

  static const String _noValue = '–';

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final userId = ref.watch(adminActorProvider).userId;

    Widget body;
    Widget stats = const SizedBox.shrink();
    if (userId == null) {
      body = const SizedBox.shrink();
    } else {
      final key = (
        userId: userId,
        offset: _offset,
        status: _status,
        kind: _kind,
        query: _query,
      );
      ref.listen(adminImagesProvider(key), (_, next) {
        if (next.hasError && !next.isLoading) _onError(next.error!);
      });
      ref.listen(adminPoolStatsProvider(userId), (_, next) {
        if (next.hasError && !next.isLoading) _onError(next.error!);
      });
      stats = _StatsRow(stats: ref.watch(adminPoolStatsProvider(userId)).value);
      final page = ref.watch(adminImagesProvider(key));
      body = page.when(
        skipLoadingOnReload: false,
        skipLoadingOnRefresh: false,
        loading: () => const _PageSkeleton(),
        error: (e, _) => _PageError(
          text: l.messageFor(GameError.fromException(e)),
          retryLabel: l.adminRetry,
          onRetry: () => ref.invalidate(adminImagesProvider(key)),
        ),
        data: (p) {
          final rows = _rows(l, p.items);
          final deletable = {
            for (final r in rows)
              if (r.deletable) r.id,
          };
          // What is ticked must be on this page and deletable.
          _selected.removeWhere((id) => !deletable.contains(id));
          return _PageBody(
            page: p,
            rows: rows,
            onOpen: (id) => context.go(AppRoutes.adminImage(id)),
            selection: deletable.isEmpty
                ? null
                : AdminImagesTableSelection(
                    selected: _selected,
                    enabled: !_busy,
                    onToggle: _toggle,
                    onToggleAll: () => _toggleAll(rows),
                    selectAllLabel: l.adminDeleteSelectAll,
                    rowLabel: l.adminDeleteSelectRow,
                  ),
            selectionBar: _publishing != null
                ? PublishProgress(
                    done: _publishing!.done,
                    total: _publishing!.total,
                    stopping: _stopPublishing,
                    onStop: () => setState(() => _stopPublishing = true),
                  )
                : _selected.isEmpty
                ? null
                : _SelectionBar(
                    count: _selected.length,
                    busy: _deleting,
                    onPublish: () => _publishSelected(l, p.items),
                    onDelete: () => _deleteSelected(l),
                    onClear: () => setState(_selected.clear),
                  ),
            notice: _publishResult != null
                ? PublishResultView(result: _publishResult!)
                : _deleteNotice == null
                ? null
                : AdminNotice(
                    message: _deleteNotice!,
                    isError: _deleteNoticeIsError,
                  ),
            onPrevious: p.hasPrevious && !_busy
                ? () => setState(() {
                    _offset = (p.offset - adminPageSize).clamp(0, p.total);
                    _selected.clear();
                  })
                : null,
            onNext: p.hasNext && !_busy
                ? () => setState(() {
                    _offset = p.offset + adminPageSize;
                    _selected.clear();
                  })
                : null,
          );
        },
      );
    }

    return AdminScaffold(
      sidebar: (horizontal) => _sidebar(l, horizontal),
      title: l.adminImagesTitle,
      action: Wrap(
        spacing: AppSpacing.s12,
        runSpacing: AppSpacing.s12,
        children: [
          AppButton(
            label: l.adminBulkOpen,
            variant: AppButtonVariant.secondary,
            size: AppButtonSize.cta,
            leadingIcon: LucideIcons.fileUp,
            onPressed: () => context.go(AppRoutes.adminBulk),
          ),
          AppButton(
            label: l.adminNewImage,
            size: AppButtonSize.cta,
            leadingIcon: LucideIcons.plus,
            leadingIconColor: AppColors.onAccent,
            onPressed: () => context.go(AppRoutes.adminImageNew),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          stats,
          const SizedBox(height: AppSpacing.s20),
          _FilterRow(
            controller: _searchController,
            onSearchChanged: _onSearchChanged,
            status: _status,
            kind: _kind,
            onStatus: _busy ? null : _setStatus,
            onKind: _busy ? null : _setKind,
          ),
          const SizedBox(height: AppSpacing.s20),
          body,
        ],
      ),
    );
  }
}

/// The four counters: one row from [AppSizes.adminStatPairBreakpoint] up,
/// two by two below. [stats] is null while loading or after a failed read.
class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.stats});

  final AdminPoolStats? stats;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final s = stats;
    final cards = [
      PoolStatCard(
        label: l.adminStatPublished,
        value: s == null ? null : '${s.published}',
        suffix: s == null ? null : '/ ${s.target}',
        progress: s?.progress ?? 0,
        highlighted: true,
      ),
      PoolStatCard(
        label: l.adminStatReview,
        value: s == null ? null : '${s.inReview}',
      ),
      PoolStatCard(
        label: l.adminStatDraft,
        value: s == null ? null : '${s.draft}',
      ),
      PoolStatCard(
        label: l.adminStatDaily,
        value: s == null ? null : l.adminStatDays(s.dailyScheduledDays),
      ),
    ];
    const gap = AppSpacing.s12;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= AppSizes.adminStatPairBreakpoint) {
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < cards.length; i++) ...[
                  if (i > 0) const SizedBox(width: gap),
                  Expanded(child: cards[i]),
                ],
              ],
            ),
          );
        }
        Widget pair(Widget a, Widget b) => IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: a),
              const SizedBox(width: gap),
              Expanded(child: b),
            ],
          ),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            pair(cards[0], cards[1]),
            const SizedBox(height: gap),
            pair(cards[2], cards[3]),
          ],
        );
      },
    );
  }
}

/// Search box and the two chip groups (status | kind), wrapping with 10 px
/// gaps. A chip is a toggle: the selected one is announced as pressed.
class _FilterRow extends StatelessWidget {
  const _FilterRow({
    required this.controller,
    required this.onSearchChanged,
    required this.status,
    required this.kind,
    required this.onStatus,
    required this.onKind,
  });

  final TextEditingController controller;
  final ValueChanged<String> onSearchChanged;
  final String? status;
  final String? kind;

  /// null = disabled (a bulk run is under way).
  final ValueChanged<String?>? onStatus;
  final ValueChanged<String?>? onKind;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    Widget group(String label, List<Widget> chips) => Semantics(
      container: true,
      label: label,
      child: Wrap(
        spacing: AppSpacing.s10,
        runSpacing: AppSpacing.s10,
        children: chips,
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) => Wrap(
        spacing: AppSpacing.s10,
        runSpacing: AppSpacing.s10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: AppSizes.adminSearchMinWidth,
              maxWidth: AppSizes.adminSearchMaxWidth,
            ),
            child: AdminSearchField(
              controller: controller,
              hintText: l.adminSearchHint,
              semanticLabel: l.adminSearchLabel,
              maxLength: adminQueryMaxLength,
              onChanged: onSearchChanged,
            ),
          ),
          group(l.adminFilterStatusGroup, [
            for (final v in adminStatusFilters)
              SelectChip(
                label: l.adminStatusFilterLabel(v),
                selected: status == v,
                multi: true,
                onTap: onStatus == null ? null : () => onStatus!(v),
              ),
          ]),
          // The divider only makes sense while both groups share one line.
          if (constraints.maxWidth >= AppSizes.adminFilterDividerMinWidth)
            const SizedBox(
              width: AppSizes.borderWidth,
              height: AppSizes.adminFilterDividerHeight,
              child: ColoredBox(color: AppColors.border),
            ),
          group(l.adminFilterKindGroup, [
            for (final v in adminKindFilters)
              SelectChip(
                label: l.adminKindFilterLabel(v),
                selected: kind == v,
                multi: true,
                onTap: onKind == null ? null : () => onKind!(v),
              ),
          ]),
        ],
      ),
    );
  }
}

class _PageBody extends StatelessWidget {
  const _PageBody({
    required this.page,
    required this.rows,
    required this.onOpen,
    required this.onPrevious,
    required this.onNext,
    this.selection,
    this.selectionBar,
    this.notice,
  });

  final AdminImagePage page;
  final List<AdminImageRow> rows;
  final ValueChanged<String> onOpen;
  final AdminImagesTableSelection? selection;
  final Widget? selectionBar;
  final Widget? notice;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final labels = AdminImagesTableLabels(
      image: l.adminColImage,
      kind: l.adminColKind,
      years: l.adminColYears,
      country: l.adminColCountry,
      era: l.adminColEra,
      license: l.adminColLicense,
      status: l.adminColStatus,
      edit: l.adminEdit,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l.adminTotalCount(page.total),
          style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppSpacing.s16),
        if (notice != null) ...[
          notice!,
          const SizedBox(height: AppSpacing.s12),
        ],
        if (selectionBar != null) ...[
          selectionBar!,
          const SizedBox(height: AppSpacing.s12),
        ],
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.all(AppSpacing.s24),
            child: Text(
              l.adminImagesEmpty,
              textAlign: TextAlign.center,
              style: AppTextStyles.body.copyWith(color: AppColors.textMuted),
            ),
          )
        else
          AdminImagesTable(
            labels: labels,
            rows: rows,
            onOpen: onOpen,
            selection: selection,
          ),
        if (page.total > page.limit) ...[
          const SizedBox(height: AppSpacing.s20),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.s16,
            runSpacing: AppSpacing.s12,
            children: [
              Text(
                l.adminPageRange(
                  page.offset + 1,
                  page.offset + page.items.length,
                  page.total,
                ),
                style: AppTextStyles.bodySmall.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppButton(
                    label: l.adminPagePrev,
                    variant: AppButtonVariant.secondary,
                    size: AppButtonSize.small,
                    leadingIcon: LucideIcons.chevronLeft,
                    onPressed: onPrevious,
                  ),
                  const SizedBox(width: AppSpacing.s8),
                  AppButton(
                    label: l.adminPageNext,
                    variant: AppButtonVariant.secondary,
                    size: AppButtonSize.small,
                    trailingIcon: LucideIcons.chevronRight,
                    onPressed: onNext,
                  ),
                ],
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// "N selected | Publish | Clear ... Delete" above the table (A8.5, R1).
/// Publishing is the filled button on the left; deleting is the red text with
/// the bin, alone at the right end (on a narrow page on its own line).
class _SelectionBar extends StatelessWidget {
  const _SelectionBar({
    required this.count,
    required this.busy,
    required this.onPublish,
    required this.onDelete,
    required this.onClear,
  });

  final int count;
  final bool busy;
  final VoidCallback onPublish;
  final VoidCallback onDelete;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final delete = AppButton(
      label: busy ? l.adminDeleteBusy : l.adminDeleteSelected,
      variant: AppButtonVariant.dangerText,
      size: AppButtonSize.medium,
      leadingIcon: LucideIcons.trash2,
      onPressed: busy ? null : onDelete,
    );
    final rest = Wrap(
      spacing: AppSpacing.s12,
      runSpacing: AppSpacing.s8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            l.adminDeleteSelectedCount(count),
            style: AppTextStyles.body.copyWith(color: AppColors.textPrimary),
          ),
        ),
        AppButton(
          label: l.adminPublishSelected,
          size: AppButtonSize.medium,
          onPressed: busy ? null : onPublish,
        ),
        AppButton(
          label: l.adminDeleteClearSelection,
          variant: AppButtonVariant.text,
          size: AppButtonSize.medium,
          onPressed: busy ? null : onClear,
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) =>
          constraints.maxWidth >= AppSizes.adminStatPairBreakpoint
          ? Row(
              children: [
                Expanded(child: rest),
                const SizedBox(width: AppSpacing.s24),
                delete,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                rest,
                const SizedBox(height: AppSpacing.s8),
                delete,
              ],
            ),
    );
  }
}

class _PageSkeleton extends StatelessWidget {
  const _PageSkeleton();

  @override
  Widget build(BuildContext context) => SizedBox(
    height: AppSizes.adminTableSkeletonHeight,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.card),
      child: const SkeletonBox(),
    ),
  );
}

class _PageError extends StatelessWidget {
  const _PageError({
    required this.text,
    required this.retryLabel,
    required this.onRetry,
  });

  final String text;
  final String retryLabel;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        liveRegion: true,
        child: Text(
          text,
          style: AppTextStyles.body.copyWith(color: AppColors.danger),
        ),
      ),
      const SizedBox(height: AppSpacing.s16),
      AppButton(label: retryLabel, onPressed: onRetry),
    ],
  );
}
