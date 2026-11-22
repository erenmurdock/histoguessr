import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_router.dart';
import '../../core/api/models/profile_models.dart';
import '../../core/auth/return_path.dart';
import '../../core/format/score_format.dart';
import '../../core/locale/locale_controller.dart';
import '../../core/profile/display_name.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_sizes.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/auth_header_action.dart';
import '../../core/widgets/brand_logo.dart';
import '../../core/widgets/era_bars.dart';
import '../../core/widgets/legal_links.dart';
import '../../core/widgets/nav_link.dart';
import '../../core/widgets/profile_card.dart';
import '../../core/widgets/recent_games_list.dart';
import '../../core/widgets/segmented_control.dart';
import '../../core/widgets/skeleton_box.dart';
import '../../core/widgets/stat_card.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/game_error_l10n.dart';
import '../../l10n/legal_labels_l10n.dart';
import '../../l10n/play_setup_l10n.dart';
import '../game_over/open_legal_page.dart';
import 'delete_account_dialog.dart';
import 'profile_controller.dart';

/// `/profil` (A7.3): numbers about the player's finished games, display name,
/// language, data download and account deletion. Permanent accounts only: a
/// guest is sent to the login page and brought back here.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  /// An era needs this many completed rounds to count for the tip.
  static const int minRoundsForTip = 3;

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final TextEditingController _name = TextEditingController();
  bool _loadStarted = false;

  /// A permanent session was seen here: turning into a guest afterwards
  /// (sign out, deleted account) is handled by that action's own navigation,
  /// not by the guest redirect.
  bool _seenPermanent = false;
  bool _nameFilled = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  AppLocalizations get _l => AppLocalizations.of(context);
  String get _lang => Localizations.localeOf(context).languageCode;
  ProfileController get _ctrl => ref.read(profileControllerProvider.notifier);
  bool get _wide =>
      MediaQuery.sizeOf(context).width >= AppSizes.profileTwoColumnBreakpoint;

  Future<void> _confirmDelete() async {
    final result = await showDialog<DeleteDialogResult>(
      context: context,
      builder: (_) => const DeleteAccountDialog(),
    );
    if (!mounted) return;
    switch (result) {
      case DeleteDialogResult.deleted:
        context.go(AppRoutes.play);
      case DeleteDialogResult.reauth:
        context.go(loginLocation(AppRoutes.profile, reauth: true));
      case DeleteDialogResult.cancelled || null:
        break;
    }
  }

  void _chooseLanguage(String code) {
    ref.read(localeProvider.notifier).choose(code);
    _ctrl.rememberLanguage(code);
  }

  @override
  Widget build(BuildContext context) {
    final l = _l;
    final snap = ref.watch(authSnapshotProvider).value;
    final isGuest = snap?.isAnonymous ?? false;

    if (snap != null && !isGuest) _seenPermanent = true;

    // Guests have no profile: log in, then come back here.
    if (isGuest && !_seenPermanent) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.go(loginLocation(AppRoutes.profile));
      });
    } else if (snap != null && !isGuest && !_loadStarted) {
      _loadStarted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _ctrl.load();
      });
    }

    final s = ref.watch(profileControllerProvider);
    final overview = s.overview;
    if (overview != null && !_nameFilled) {
      _nameFilled = true;
      _name.text = overview.displayName ?? '';
    }

    final side = MediaQuery.sizeOf(context).width < AppSizes.breakpointCompact
        ? AppSizes.pagePaddingMobile
        : AppSizes.pagePaddingDesktop;

    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppHeader(
            leading: BrandLogo(onTap: () => context.go(AppRoutes.play)),
            trailing: [
              NavLink(
                label: l.playNavPlay,
                onTap: () => context.go(AppRoutes.play),
              ),
              NavLink(
                label: l.playNavDaily,
                onTap: () => context.go(AppRoutes.daily),
              ),
              const AuthHeaderAction(active: true),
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
                      AppSpacing.s24,
                      side,
                      AppSpacing.s32,
                    ),
                    child: _body(s, snap?.initial ?? '?'),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(ProfileState s, String initial) {
    final l = _l;
    switch (s.phase) {
      case ProfilePhase.loading:
        return const _Skeleton();
      case ProfilePhase.failed:
        return AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.loadError == null
                    ? l.errorUnknownGameError
                    : l.messageFor(s.loadError!),
                style: AppTextStyles.body.copyWith(color: AppColors.danger),
              ),
              const SizedBox(height: AppSpacing.s12),
              AppButton(
                label: l.profileRetry,
                variant: AppButtonVariant.secondary,
                onPressed: _ctrl.load,
              ),
            ],
          ),
        );
      case ProfilePhase.ready:
        final o = s.overview!;
        final left = _leftColumn(o, s, initial);
        final right = _rightColumn(o);
        if (_wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: AppSizes.profileSidebarWidth, child: left),
              const SizedBox(width: AppSpacing.s24),
              Expanded(child: right),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ProfileCard(
              initial: initial,
              name: o.displayName ?? l.profileNoName,
              since: _since(o),
              avatarSemanticLabel: l.profileAvatarSemantic,
            ),
            const SizedBox(height: AppSpacing.s16),
            right,
            const SizedBox(height: AppSpacing.s16),
            _settings(s),
          ],
        );
    }
  }

  String _since(ProfileOverview o) => _l.profileMemberSince(
    MaterialLocalizations.of(context).formatMonthYear(o.memberSince.toLocal()),
  );

  Widget _leftColumn(ProfileOverview o, ProfileState s, String initial) {
    final l = _l;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ProfileCard(
          initial: initial,
          name: o.displayName ?? l.profileNoName,
          since: _since(o),
          avatarSemanticLabel: l.profileAvatarSemantic,
        ),
        const SizedBox(height: AppSpacing.s16),
        _settings(s),
      ],
    );
  }

  String? _nameMessage(ProfileState s) {
    final l = _l;
    final p = s.nameProblem;
    if (p != null) {
      return switch (p) {
        DisplayNameProblem.tooShort => l.profileNameTooShort,
        DisplayNameProblem.tooLong => l.profileNameTooLong,
        DisplayNameProblem.controlCharacter => l.profileNameControl,
      };
    }
    final e = s.nameError;
    return e == null ? null : l.messageFor(e);
  }

  Widget _settings(ProfileState s) {
    final l = _l;
    final current = ref.watch(localeProvider).languageCode;
    final nameMessage = _nameMessage(s);
    final exportMessage = s.exportError != null
        ? l.messageFor(s.exportError!)
        : s.exportFailed
        ? l.profileExportFailed
        : null;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              l.profileSettings,
              style: AppTextStyles.title2.copyWith(fontSize: 20),
            ),
          ),
          const SizedBox(height: AppSpacing.s16),
          AppTextField(
            label: l.profileDisplayName,
            controller: _name,
            hintText: l.profileDisplayNameHint,
            errorText: nameMessage,
            enabled: !s.nameSaving,
            textInputAction: TextInputAction.done,
            onChanged: (_) => _ctrl.nameEdited(),
            onSubmitted: (v) => _ctrl.saveName(v),
          ),
          const SizedBox(height: AppSpacing.s10),
          Row(
            children: [
              AppButton(
                label: s.nameSaving ? l.profileSaving : l.profileSave,
                size: AppButtonSize.small,
                variant: AppButtonVariant.secondary,
                onPressed: s.nameSaving
                    ? null
                    : () => _ctrl.saveName(_name.text),
              ),
              if (s.nameSaved) ...[
                const SizedBox(width: AppSpacing.s12),
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      l.profileSaved,
                      style: AppTextStyles.bodySmall.copyWith(
                        color: AppColors.success,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.s20),
          Text(
            l.profileLanguage,
            style: AppTextStyles.label.copyWith(
              fontSize: 13,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.s8),
          SegmentedControl<String>(
            semanticLabel: l.profileLanguage,
            value: current,
            onChanged: _chooseLanguage,
            options: [
              SegmentedOption(value: 'tr', label: l.profileLanguageTr),
              SegmentedOption(value: 'en', label: l.profileLanguageEn),
            ],
          ),
          const SizedBox(height: AppSpacing.s16),
          const Divider(
            height: AppSizes.borderWidth,
            thickness: AppSizes.borderWidth,
            color: AppColors.border,
          ),
          const SizedBox(height: AppSpacing.s16),
          AppButton(
            label: s.exporting ? l.profileExporting : l.profileExport,
            variant: AppButtonVariant.secondary,
            fullWidth: true,
            onPressed: s.exporting ? null : _ctrl.exportData,
          ),
          if (exportMessage != null || s.exportDone) ...[
            const SizedBox(height: AppSpacing.s8),
            Semantics(
              liveRegion: true,
              child: Text(
                exportMessage ?? l.profileExported,
                style: AppTextStyles.bodySmall.copyWith(
                  color: exportMessage == null
                      ? AppColors.success
                      : AppColors.danger,
                ),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.s8),
          AppButton(
            label: l.profileDelete,
            variant: AppButtonVariant.dangerText,
            fullWidth: true,
            onPressed: _confirmDelete,
          ),
          AppButton(
            label: l.authSignOut,
            variant: AppButtonVariant.text,
            fullWidth: true,
            onPressed: () => signOutToGuest(context, ref),
          ),
          const SizedBox(height: AppSpacing.s8),
          LegalLinks(
            labels: l.legalLabels(),
            alignment: WrapAlignment.start,
            onOpen: (page) => openLegalPage(ref, page),
          ),
        ],
      ),
    );
  }

  Widget _rightColumn(ProfileOverview o) {
    final l = _l;
    if (!o.hasGames) {
      return AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(l.profileEmptyTitle, style: AppTextStyles.title2),
            ),
            const SizedBox(height: AppSpacing.s8),
            Text(
              l.profileEmptyBody,
              style: AppTextStyles.body.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.s16),
            AppButton(
              label: l.profileEmptyPlay,
              size: AppButtonSize.large,
              onPressed: () => context.go(AppRoutes.play),
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _stats(o),
        const SizedBox(height: AppSpacing.s16),
        _eras(o),
        const SizedBox(height: AppSpacing.s16),
        _recent(o),
      ],
    );
  }

  Widget _stats(ProfileOverview o) {
    final l = _l;
    String score(int? v) =>
        v == null ? l.profileStatNone : formatScore(v, _lang);
    final cards = [
      StatCard(
        label: l.profileStatGames,
        value: formatScore(o.gamesPlayed, _lang),
      ),
      StatCard(label: l.profileStatAverage, value: score(o.averageScore)),
      StatCard(label: l.profileStatBest, value: score(o.bestScore)),
      StatCard(
        label: l.profileStatStreak,
        value: l.profileStatStreakValue(o.dailyStreak),
        highlighted: true,
      ),
    ];
    return LayoutBuilder(
      builder: (context, c) {
        final columns = c.maxWidth >= 560 ? 4 : 2;
        final gap = AppSpacing.s12;
        final width = (c.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final card in cards) SizedBox(width: width, child: card),
          ],
        );
      },
    );
  }

  Widget _eras(ProfileOverview o) {
    final l = _l;
    final entries = [
      for (final e in o.eras)
        EraBarEntry(
          label: l.eraName(e.eraId),
          value: e.averageRoundScore,
          valueText: e.averageRoundScore == null
              ? l.profileEraNoData
              : formatScore(e.averageRoundScore!, _lang),
        ),
    ];
    final ranked = [
      for (final e in o.eras)
        if (e.averageRoundScore != null &&
            e.rounds >= ProfileScreen.minRoundsForTip)
          e,
    ];
    var tip = l.profileEraGeneric;
    if (ranked.length >= 2) {
      var best = ranked.first;
      var worst = ranked.first;
      for (final e in ranked) {
        if (e.averageRoundScore! > best.averageRoundScore!) best = e;
        if (e.averageRoundScore! < worst.averageRoundScore!) worst = e;
      }
      if (best.eraId != worst.eraId) {
        tip = l.profileEraBestWorst(
          l.eraName(best.eraId),
          l.eraName(worst.eraId),
        );
      }
    }
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              l.profileEraTitle,
              style: AppTextStyles.title2.copyWith(fontSize: 20),
            ),
          ),
          const SizedBox(height: AppSpacing.s4),
          Text(
            l.profileEraSubtitle,
            style: AppTextStyles.bodySmall.copyWith(color: AppColors.textMuted),
          ),
          const SizedBox(height: AppSpacing.s16),
          EraBars(entries: entries),
          const SizedBox(height: AppSpacing.s16),
          Text(
            tip,
            style: AppTextStyles.bodySmall.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _recent(ProfileOverview o) {
    final l = _l;
    final dates = MaterialLocalizations.of(context);
    final entries = [
      for (final g in o.recent)
        RecentGameEntry(
          title: g.isDaily
              ? l.profileRecentDaily
              : l.profileRecentFree(
                  l.profileRecentFilters(
                    l.eraSummary(g.eraIds),
                    l.regionName(g.regionId),
                  ),
                ),
          date: dates.formatMediumDate(
            (g.isDaily && g.dailyDate != null
                    ? DateTime.tryParse(g.dailyDate!)
                    : null) ??
                g.finishedAt.toLocal(),
          ),
          score: formatScore(g.totalScore, _lang),
          onTap: () => context.go(AppRoutes.game(g.gameId)),
        ),
    ];
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              l.profileRecentTitle,
              style: AppTextStyles.title2.copyWith(fontSize: 20),
            ),
          ),
          const SizedBox(height: AppSpacing.s8),
          RecentGamesList(entries: entries, openLabel: l.profileRecentOpen),
        ],
      ),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: 96, child: SkeletonBox()),
        SizedBox(height: AppSpacing.s16),
        SizedBox(height: 96, child: SkeletonBox()),
        SizedBox(height: AppSpacing.s16),
        SizedBox(height: 220, child: SkeletonBox()),
      ],
    );
  }
}
