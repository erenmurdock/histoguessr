import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/app_router.dart';
import '../../core/format/score_format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_sizes.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/auth_header_action.dart';
import '../../core/widgets/brand_logo.dart';
import '../../core/widgets/definition_row.dart';
import '../../core/widgets/interactive_surface.dart';
import '../../core/widgets/nav_link.dart';
import '../../core/widgets/play_filter_card.dart';
import '../../core/widgets/segmented_control.dart';
import '../../core/widgets/segmented_tabs.dart';
import '../../core/widgets/select_chip.dart';
import '../../core/widgets/skeleton_box.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/game_error_l10n.dart';
import '../../l10n/play_setup_l10n.dart';
import 'play_setup_controller.dart';
import 'play_setup_state.dart';

/// Free Play setup (`/oyna`): era, region, image type and round time, the
/// game summary with the image pool size, and the start button.
class PlaySetupScreen extends ConsumerStatefulWidget {
  const PlaySetupScreen({super.key});

  /// Highest score of a 5-round game (5 × 10.000).
  static const int maxScore = 50000;

  @override
  ConsumerState<PlaySetupScreen> createState() => _PlaySetupScreenState();
}

class _PlaySetupScreenState extends ConsumerState<PlaySetupScreen> {
  static const String _tabDaily = 'daily';
  static const String _tabFree = 'free';

  AppLocalizations get _l => AppLocalizations.of(context);
  String get _lang => Localizations.localeOf(context).languageCode;
  PlaySetupController get _ctrl =>
      ref.read(playSetupControllerProvider.notifier);

  /// Short windows (browser viewport under ~860 px): tighter paddings so the
  /// page needs no scrolling at 1440×800 / 1920×910 browser sizes.
  bool get _tight => MediaQuery.sizeOf(context).height < 860;

  double get _gap => _tight ? AppSpacing.s12 : AppSpacing.s16;

  bool get _wide =>
      MediaQuery.sizeOf(context).width >= AppSizes.guessStackBreakpoint;

  Future<void> _start() async {
    final id = await _ctrl.start();
    if (id != null && mounted) context.go(AppRoutes.game(id));
  }

  void _openDaily() => context.go(AppRoutes.daily);

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(playSetupControllerProvider);
    final l = _l;
    final side =
        AppSizes.screenSizeForWidth(MediaQuery.sizeOf(context).width) ==
            ScreenSize.compact
        ? AppSizes.pagePaddingMobile
        : AppSizes.pagePaddingDesktop;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppHeader(
            leading: BrandLogo(onTap: () => context.go(AppRoutes.play)),
            trailing: [
              NavLink(label: l.playNavPlay, active: true, onTap: () {}),
              NavLink(label: l.playNavDaily, onTap: _openDaily),
              const AuthHeaderAction(),
            ],
          ),
          Expanded(
            child: SingleChildScrollView(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppSizes.maxContentWidth,
                  ),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      side,
                      _tight ? AppSpacing.s20 : AppSpacing.s32,
                      side,
                      _tight ? AppSpacing.s20 : AppSpacing.s32,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _titleRow(l),
                        SizedBox(
                          height: _tight ? AppSpacing.s16 : AppSpacing.s24,
                        ),
                        if (s.loadError != null)
                          _loadError(l, s.loadError!)
                        else
                          _body(l, s),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---- title ----------------------------------------------------------------

  Widget _titleRow(AppLocalizations l) {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.end,
      spacing: AppSpacing.s16,
      runSpacing: AppSpacing.s16,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: Text(l.playTitle, style: AppTextStyles.headline2),
            ),
            const SizedBox(height: AppSpacing.s4),
            Text(
              l.playSubtitle,
              style: AppTextStyles.body.copyWith(
                fontSize: 17,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
        SegmentedTabs<String>(
          semanticLabel: l.playTabsSemantic,
          value: _tabFree,
          options: [
            SegmentedOption(value: _tabDaily, label: l.playTabDaily),
            SegmentedOption(value: _tabFree, label: l.playTabFree),
          ],
          onChanged: (v) {
            if (v == _tabDaily) _openDaily();
          },
        ),
      ],
    );
  }

  // ---- body ------------------------------------------------------------------

  Widget _body(AppLocalizations l, PlaySetupState s) {
    final left = _filters(l, s);
    final right = _summary(l, s);
    if (!_wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          left,
          const SizedBox(height: AppSpacing.s24),
          right,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: left),
        const SizedBox(width: AppSpacing.s24),
        SizedBox(width: AppSizes.guessSidebarWidth, child: right),
      ],
    );
  }

  Widget _loadError(AppLocalizations l, Object error) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l.playOptionsError,
            style: AppTextStyles.body.copyWith(color: AppColors.danger),
          ),
          const SizedBox(height: AppSpacing.s12),
          AppButton(
            label: l.playRetry,
            variant: AppButtonVariant.tonal,
            onPressed: _ctrl.reload,
          ),
        ],
      ),
    );
  }

  // ---- filters ----------------------------------------------------------------

  Widget _filters(AppLocalizations l, PlaySetupState s) {
    final options = s.options;
    final setup = s.setup;
    final gap = SizedBox(height: _gap);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PlayFilterCard(
          dense: _tight,
          title: l.playEraTitle,
          hint: l.playEraHint,
          child: options == null
              ? _chipSkeleton()
              : Wrap(
                  spacing: AppSpacing.s10,
                  runSpacing: AppSpacing.s10,
                  children: [
                    SelectChip(
                      label: l.playEraAll,
                      selected: setup.allEras,
                      multi: true,
                      onTap: _ctrl.selectAllEras,
                    ),
                    for (final id in options.eraIds)
                      SelectChip(
                        label: l.eraName(id),
                        subLabel: l.eraRange(id),
                        selected: setup.eraIds.contains(id),
                        multi: true,
                        onTap: () => _ctrl.toggleEra(id),
                      ),
                  ],
                ),
        ),
        gap,
        PlayFilterCard(
          dense: _tight,
          title: l.playRegionTitle,
          hint: l.playRegionHint,
          child: options == null
              ? _chipSkeleton()
              : Wrap(
                  spacing: AppSpacing.s10,
                  runSpacing: AppSpacing.s10,
                  children: [
                    for (final id in <String?>[null, ...options.regionIds])
                      SelectChip(
                        label: l.regionName(id),
                        selected: setup.regionId == id,
                        role: SurfaceRole.radio,
                        onTap: () => _ctrl.selectRegion(id),
                      ),
                  ],
                ),
        ),
        gap,
        _kindAndTime(l, s),
      ],
    );
  }

  Widget _kindAndTime(AppLocalizations l, PlaySetupState s) {
    final setup = s.setup;
    final ready = s.ready;
    final kind = PlayFilterCard(
      dense: _tight,
      title: l.playKindTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!ready)
            _chipSkeleton()
          else
            Wrap(
              spacing: AppSpacing.s10,
              runSpacing: AppSpacing.s10,
              children: [
                for (final k in PlayKind.values)
                  SelectChip(
                    label: l.kindName(k),
                    selected: setup.kind == k,
                    role: SurfaceRole.radio,
                    onTap: () => _ctrl.selectKind(k),
                  ),
              ],
            ),
          const SizedBox(height: AppSpacing.s12),
          Text(
            l.playKindNote,
            style: AppTextStyles.bodySmall.copyWith(color: AppColors.textMuted),
          ),
        ],
      ),
    );
    final time = PlayFilterCard(
      dense: _tight,
      title: l.playTimeTitle,
      child: !ready
          ? _chipSkeleton()
          : Wrap(
              spacing: AppSpacing.s10,
              runSpacing: AppSpacing.s10,
              children: [
                for (final t in PlayTime.values)
                  SelectChip(
                    label: l.timeName(t),
                    selected: setup.time == t,
                    role: SurfaceRole.radio,
                    onTap: () => _ctrl.selectTime(t),
                  ),
              ],
            ),
    );
    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth < 560) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              kind,
              const SizedBox(height: AppSpacing.s16),
              time,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: kind),
            SizedBox(width: _gap),
            Expanded(child: time),
          ],
        );
      },
    );
  }

  Widget _chipSkeleton() {
    return Wrap(
      spacing: AppSpacing.s10,
      runSpacing: AppSpacing.s10,
      children: [
        for (var i = 0; i < 4; i++)
          SizedBox(
            width: 112,
            height: AppSizes.minTouchTarget,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppSizes.minTouchTarget),
              child: const SkeletonBox(),
            ),
          ),
      ],
    );
  }

  // ---- summary ----------------------------------------------------------------

  Widget _summary(AppLocalizations l, PlaySetupState s) {
    final setup = s.setup;
    final lang = _lang;
    final starting = s.busy == PlayBusy.free;
    return AppCard(
      variant: AppCardVariant.highlight,
      radius: AppRadius.card,
      padding: EdgeInsets.all(_tight ? AppSpacing.s20 : AppSpacing.s24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l.playSummaryTitle, style: AppTextStyles.title2),
          const SizedBox(height: AppSpacing.s16),
          DefinitionRow(label: l.playRowRounds, value: '5'),
          DefinitionRow(label: l.playRowEra, value: l.eraSummary(setup.eraIds)),
          DefinitionRow(
            label: l.playRowRegion,
            value: l.regionName(setup.regionId),
          ),
          DefinitionRow(label: l.playRowKind, value: l.kindName(setup.kind)),
          DefinitionRow(label: l.playRowTime, value: l.timeName(setup.time)),
          DefinitionRow(
            label: l.playRowMax,
            value: formatScore(PlaySetupScreen.maxScore, lang),
          ),
          const SizedBox(height: AppSpacing.s16),
          _poolBox(l, s, lang),
          const SizedBox(height: AppSpacing.s16),
          AppButton(
            label: starting ? l.playStarting : l.playStart,
            size: AppButtonSize.xlarge,
            fullWidth: true,
            trailingIcon: starting ? null : LucideIcons.arrowRight,
            onPressed: s.canStart ? _start : null,
          ),
          if (s.actionError != null) ...[
            const SizedBox(height: AppSpacing.s12),
            Text(
              l.messageFor(s.actionError!),
              style: AppTextStyles.bodySmall.copyWith(color: AppColors.danger),
            ),
          ],
        ],
      ),
    );
  }

  Widget _poolBox(AppLocalizations l, PlaySetupState s, String lang) {
    final c = s.count;
    final style = AppTextStyles.bodySmall.copyWith(
      color: AppColors.textSecondary,
    );
    final Widget content = switch (c) {
      PoolCountLoading() => SizedBox(
        height: 20,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppSpacing.s4),
          child: SkeletonBox(semanticLabel: l.playPoolLoading),
        ),
      ),
      PoolCountReady(:final count, :final enough) =>
        enough
            ? Text(l.playPoolCount(formatScore(count, lang)), style: style)
            : Text(
                l.playPoolNotEnough,
                style: style.copyWith(color: AppColors.danger),
              ),
      PoolCountFailed() => Text(
        l.playPoolError,
        style: style.copyWith(color: AppColors.danger),
      ),
    };
    return AppCard(
      variant: AppCardVariant.inset,
      child: Semantics(liveRegion: true, child: content),
    );
  }
}
