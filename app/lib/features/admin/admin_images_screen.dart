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
import '../../core/widgets/admin_scaffold.dart';
import '../../core/widgets/admin_sidebar.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/image_kind_badge.dart';
import '../../core/widgets/skeleton_box.dart';
import '../../core/widgets/status_badge.dart';
import '../../core/year/year_scale.dart';
import '../../l10n/admin_l10n.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/game_error_l10n.dart';
import '../../l10n/play_setup_l10n.dart';
import '../guess/guess_providers.dart';
import 'admin_providers.dart';

/// `/admin` (A8.1b): the admin frame with a plain "Image pool" page. The real
/// list design comes in A8.2. Shown only behind [AdminGate]; the data call is
/// checked again by the server (admin role + aal2).
class AdminImagesScreen extends ConsumerStatefulWidget {
  const AdminImagesScreen({super.key});

  @override
  ConsumerState<AdminImagesScreen> createState() => _AdminImagesScreenState();
}

class _AdminImagesScreenState extends ConsumerState<AdminImagesScreen> {
  int _offset = 0;

  AdminSidebar _sidebar(AppLocalizations l, bool horizontal) {
    return AdminSidebar(
      horizontal: horizontal,
      brandTag: l.adminBrandTag,
      menuLabel: l.adminNavLabel,
      backLabel: l.adminBackToGame,
      onBack: () => context.go(AppRoutes.play),
      items: [
        AdminNavItem(
          icon: LucideIcons.image,
          label: l.adminNavImages,
          active: true,
          onTap: () {},
        ),
        AdminNavItem(
          icon: LucideIcons.calendarDays,
          label: l.adminNavDaily,
          disabledHint: l.adminComingSoon,
        ),
        AdminNavItem(
          icon: LucideIcons.flag,
          label: l.adminNavReports,
          disabledHint: l.adminComingSoon,
        ),
        AdminNavItem(
          icon: LucideIcons.chartColumn,
          label: l.adminNavStats,
          disabledHint: l.adminComingSoon,
        ),
        AdminNavItem(
          icon: LucideIcons.slidersHorizontal,
          label: l.adminNavScoring,
          disabledHint: l.adminComingSoon,
        ),
      ],
    );
  }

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
    String year(int y) => formatYear(y, bcLabel: l.eraBc, adLabel: l.eraAd);
    return [
      for (final i in items)
        () {
          final a = i.answer;
          final years = a == null
              ? l.adminNoAnswer
              : (a.yearMin == a.yearMax
                    ? year(a.yearMin)
                    : '${year(a.yearMin)} – ${year(a.yearMax)}');
          final status = l.adminImageStatus(i.status);
          final kindLabel = i.isAi ? l.gameOverKindAi : l.gameOverKindReal;
          final place = '${l.eraName(i.eraId)} · ${l.regionName(i.regionId)}';
          return AdminImageRow(
            thumb: _thumb(i),
            title: i.internalTitle,
            kind: i.isAi ? ImageKind.ai : ImageKind.real,
            kindLabel: kindLabel,
            statusLabel: status,
            statusVariant: switch (i.status) {
              'published' => StatusBadgeVariant.filled,
              'review' => StatusBadgeVariant.outline,
              _ => StatusBadgeVariant.neutral,
            },
            place: place,
            years: years,
            hints: '${i.hintCount}',
            semanticLabel:
                '${i.internalTitle}, $kindLabel, $status, $place, $years, '
                '${l.adminColHints}: ${i.hintCount}',
          );
        }(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final userId = ref.watch(adminActorProvider).userId;

    Widget body;
    if (userId == null) {
      body = const SizedBox.shrink();
    } else {
      final key = (userId: userId, offset: _offset);
      ref.listen(adminImagesProvider(key), (_, next) {
        if (next.hasError && !next.isLoading) _onError(next.error!);
      });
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
        data: (p) => _PageBody(
          page: p,
          rows: _rows(l, p.items),
          onPrevious: p.hasPrevious
              ? () => setState(
                  () => _offset = (p.offset - adminPageSize).clamp(0, p.total),
                )
              : null,
          onNext: p.hasNext
              ? () => setState(() => _offset = p.offset + adminPageSize)
              : null,
        ),
      );
    }

    return AdminScaffold(
      sidebar: (horizontal) => _sidebar(l, horizontal),
      title: l.adminImagesTitle,
      action: AppButton(
        label: l.adminNewImage,
        size: AppButtonSize.cta,
        leadingIcon: LucideIcons.plus,
        leadingIconColor: AppColors.onAccent,
        // A8.3 adds the upload form; for now the action is off.
        onPressed: null,
      ),
      child: body,
    );
  }
}

class _PageBody extends StatelessWidget {
  const _PageBody({
    required this.page,
    required this.rows,
    required this.onPrevious,
    required this.onNext,
  });

  final AdminImagePage page;
  final List<AdminImageRow> rows;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final labels = AdminImagesTableLabels(
      image: l.adminColImage,
      title: l.adminColTitle,
      kind: l.adminColKind,
      status: l.adminColStatus,
      place: l.adminColPlace,
      years: l.adminColYears,
      hints: l.adminColHints,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l.adminTotalCount(page.total),
          style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppSpacing.s20),
        if (rows.isEmpty)
          Text(
            l.adminImagesEmpty,
            style: AppTextStyles.body.copyWith(color: AppColors.textMuted),
          )
        else
          AdminImagesTable(labels: labels, rows: rows),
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

class _PageSkeleton extends StatelessWidget {
  const _PageSkeleton();

  @override
  Widget build(BuildContext context) => SizedBox(
    height: AppSizes.adminTableSkeletonHeight,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.r18),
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
