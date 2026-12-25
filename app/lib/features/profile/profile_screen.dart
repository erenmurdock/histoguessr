import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_router.dart';
import '../../core/api/models/profile_models.dart';
import '../../core/auth/return_path.dart';
import '../../core/format/score_format.dart';
import '../../core/locale/locale_controller.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_page_theme.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/auth_header_action.dart';
import '../../core/widgets/avatar_image.dart';
import '../../core/widgets/era_bars.dart';
import '../../core/widgets/film_header.dart';
import '../../core/widgets/film_notice.dart';
import '../../core/widgets/film_photo_strip.dart';
import '../../core/widgets/focus_ring_ground.dart';
import '../../core/widgets/legal_links.dart';
import '../../core/widgets/option_grid.dart';
import '../../core/widgets/recent_games_list.dart';
import '../../core/widgets/skeleton_box.dart';
import '../../core/widgets/stat_card.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/game_error_l10n.dart';
import '../../l10n/legal_labels_l10n.dart';
import '../../l10n/play_setup_l10n.dart';
import '../admin/admin_providers.dart';
import '../game_over/open_legal_page.dart';
import '../guess/guess_providers.dart';
import '../profile_setup/identity_form.dart';
import '../profile_setup/identity_form_view.dart';
import 'delete_account_dialog.dart';
import 'profile_controller.dart';

/// `/profil` (A7.3): numbers about the player's finished games, nickname and
/// avatar (A11.0a), language, data download and account deletion. Permanent accounts only: a
/// guest is sent to the login page and brought back here.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  /// An era needs this many completed rounds to count for the tip.
  static const int minRoundsForTip = 3;

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _loadStarted = false;

  /// A permanent session was seen here: turning into a guest afterwards
  /// (sign out, deleted account) is handled by that action's own navigation,
  /// not by the guest redirect.
  bool _seenPermanent = false;

  AppLocalizations get _l => AppLocalizations.of(context);
  String get _lang => Localizations.localeOf(context).languageCode;
  ProfileController get _ctrl => ref.read(profileControllerProvider.notifier);
  bool get _phone => isPhonePage(context);
  bool get _narrow =>
      !_phone && MediaQuery.sizeOf(context).width < AppPageSizes.profileNarrow;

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
    // Keeps the nickname / avatar form alive from the click that fills it
    // until its dialog listens.
    ref.watch(identityFormProvider.select((f) => f.initialized));

    return switch (s.phase) {
      ProfilePhase.failed => FilmNotice(
        current: FilmNav.profile,
        message: s.loadError == null
            ? l.errorUnknownGameError
            : l.messageFor(s.loadError!),
        actionLabel: l.profileRetry,
        onAction: _ctrl.load,
      ),
      ProfilePhase.loading => _page(
        top: _box(AppColors.dock, AppPageSizes.profileAvatar),
        below: _columns([
          for (var i = 0; i < 3; i++)
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.card),
              child: const SizedBox(
                height: AppPageSizes.overCardMin,
                child: SkeletonBox(),
              ),
            ),
        ]),
      ),
      ProfilePhase.ready => _page(
        top: _top(overview!),
        below: overview.hasGames
            ? _columns([_eras(overview), _recent(overview), _settings(s)])
            : _columns([_empty(), _settings(s)]),
      ),
    };
  }

  // ---- page ---------------------------------------------------------------

  Widget _box(Color color, double height) => Container(
    height: height,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(AppRadius.card),
    ),
  );

  /// Who and the numbers on film, the cards below.
  Widget _page({required Widget top, required Widget below}) {
    final body = PageFrame(
      top: AppSpacing.s18,
      bottom: AppSpacing.s20,
      child: below,
    );
    return FilmPage(
      current: FilmNav.profile,
      holes: false,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ColoredBox(
            color: AppColors.film,
            child: FocusRingGround(
              child: PageFrame(
                top: AppSpacing.s4,
                bottom: AppSpacing.s12,
                child: top,
              ),
            ),
          ),
          const ColoredBox(color: AppColors.film, child: FilmHoles()),
          if (_phone) body else Expanded(child: body),
        ],
      ),
    );
  }

  /// The last card (settings) keeps its width, the others share the rest.
  Widget _columns(List<Widget> cards) {
    if (_phone) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < cards.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.s12),
            cards[i],
          ],
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < cards.length - 1; i++) ...[
          Expanded(flex: i == 0 ? 25 : 22, child: cards[i]),
          const SizedBox(width: AppSpacing.s16),
        ],
        SizedBox(
          width: _narrow
              ? AppPageSizes.profileSettingsNarrow
              : AppPageSizes.profileSettings,
          child: cards.last,
        ),
      ],
    );
  }

  Widget _card(List<Widget> children, {double? spacing}) => Container(
    padding: EdgeInsets.symmetric(
      horizontal: _phone || _narrow ? AppSpacing.s16 : AppSpacing.s22,
      vertical: _phone ? AppSpacing.s16 : AppSpacing.s18,
    ),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.card),
    ),
    child: Column(
      mainAxisSize: _phone ? MainAxisSize.min : MainAxisSize.max,
      // Free height goes between the groups in equal parts.
      mainAxisAlignment: spacing == null
          ? MainAxisAlignment.start
          : MainAxisAlignment.spaceBetween,
      spacing: spacing ?? 0,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );

  Widget _heading(String text) => Semantics(
    header: true,
    child: Text(text, style: AppPageText.display(28)),
  );

  // ---- who and numbers ----------------------------------------------------

  Widget _top(ProfileOverview o) {
    final gap = SizedBox(
      width: _narrow ? AppSpacing.s16 : AppSpacing.s20,
      height: AppSpacing.s12,
    );
    if (_phone) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [_identity(o), gap, _stats(o)],
      );
    }
    return Row(
      children: [
        SizedBox(width: AppPageSizes.profileIdentity, child: _identity(o)),
        gap,
        Expanded(child: _stats(o)),
      ],
    );
  }

  Widget _identity(ProfileOverview o) {
    final l = _l;
    return Row(
      children: [
        AvatarImage(
          avatarId: o.avatarId,
          size: _phone
              ? AppPageSizes.profileAvatarPhone
              : AppPageSizes.profileAvatar,
          semanticLabel: l.profileAvatarSemantic,
          ground: AppColors.border,
        ),
        const SizedBox(width: AppSpacing.s18),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  o.displayName ?? l.profileNoName,
                  style: AppPageText.display(
                    _phone ? 36 : 44,
                    color: AppColors.onDock,
                    height: 1,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.s4),
              Text(
                l.profileMemberSince(
                  MaterialLocalizations.of(context)
                      .formatMonthYear(o.memberSince.toLocal()),
                ),
                style: AppPageText.body(16, color: AppColors.roundDone),
              ),
              const SizedBox(height: AppSpacing.s8),
              AppButton(
                key: const ValueKey('edit-identity'),
                label: l.profileEditIdentity,
                variant: AppButtonVariant.outlineDark,
                size: AppButtonSize.nav,
                onPressed: () => _editIdentity(o),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// The nickname + avatar form (A11.0a) over the page; on a phone it takes
  /// the whole screen.
  Future<void> _editIdentity(ProfileOverview o) async {
    final l = _l;
    // Starts from the profile every time; unsaved edits are not kept.
    ref
        .read(identityFormProvider.notifier)
        .init(
          name: o.displayName ?? '',
          avatarId: o.avatarId,
          changes: o.changes,
        );
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        void close([bool saved = false]) =>
            Navigator.of(dialogContext).pop(saved);
        final form = SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.s20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  l.identitySectionTitle,
                  style: AppPageText.display(32),
                ),
              ),
              const SizedBox(height: AppSpacing.s16),
              IdentityFormView(
                actionLabel: l.profileSave,
                actionKey: const ValueKey('identity-save'),
                actionSize: AppButtonSize.large,
                actionFullWidth: true,
                showPreview: false,
                avatarColumns: isPhonePage(dialogContext)
                    ? AppPageSizes.profileAvatarColumnsPhone
                    : AppPageSizes.profileAvatarColumns,
                onSaved: (identity) {
                  _ctrl.identitySaved(identity);
                  close(true);
                },
              ),
              const SizedBox(height: AppSpacing.s10),
              AppButton(
                key: const ValueKey('identity-close'),
                label: l.profileClose,
                size: AppButtonSize.large,
                variant: AppButtonVariant.outlined,
                fullWidth: true,
                onPressed: close,
              ),
            ],
          ),
        );
        if (isPhonePage(dialogContext)) {
          return Dialog.fullscreen(
            backgroundColor: AppColors.surface,
            child: SafeArea(child: form),
          );
        }
        return Dialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.card),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppPageSizes.profileDialog,
            ),
            child: form,
          ),
        );
      },
    );
    if (!mounted || saved != true) return;
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(l.profileSaved)));
  }

  Widget _stats(ProfileOverview o) {
    final l = _l;
    final small = _phone || _narrow;
    String score(int? v) =>
        v == null ? l.profileStatNone : formatScore(v, _lang);
    final games = StatCard(
      label: l.profileStatGames,
      value: formatScore(o.gamesPlayed, _lang),
      small: small,
    );
    final average = StatCard(
      label: l.profileStatAverage,
      value: score(o.averageScore),
      small: small,
    );
    final best = StatCard(
      label: l.profileStatBest,
      value: score(o.bestScore),
      small: small,
    );
    final streak = StatCard(
      label: l.profileStatStreak,
      value: formatScore(o.dailyStreak, _lang),
      semanticValue: l.profileStatStreakValue(o.dailyStreak),
      small: small,
    );
    Widget row(List<(int, Widget)> cells) => IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < cells.length; i++) ...[
            if (i > 0) SizedBox(width: small ? AppSpacing.s8 : AppSpacing.s12),
            Expanded(flex: cells[i].$1, child: cells[i].$2),
          ],
        ],
      ),
    );
    if (!small) {
      return row([(7, games), (15, average), (15, best), (7, streak)]);
    }
    return Column(
      children: [
        row([(1, games), (2, average)]),
        const SizedBox(height: AppSpacing.s8),
        row([(1, streak), (2, best)]),
      ],
    );
  }

  // ---- cards --------------------------------------------------------------

  /// No game yet: an invitation, beside a photo where there is room.
  Widget _empty() {
    final l = _l;
    final text = [
      _heading(l.profileEmptyTitle),
      const SizedBox(height: AppSpacing.s8),
      Text(
        l.profileEmptyBody,
        style: AppPageText.body(18, color: AppColors.textSecondary),
      ),
      const SizedBox(height: AppSpacing.s16),
      AppButton(
        label: l.profileEmptyPlay,
        size: AppButtonSize.page,
        fullWidth: true,
        onPressed: () => context.go(AppRoutes.play),
      ),
    ];
    if (_phone) return _card(text);
    return _card([
      Expanded(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Expanded(
              flex: 5,
              child: SizedBox(
                height: AppPageSizes.overCardMin,
                child: ShowPhotoFrame(photo: ShowPhoto.newYork),
              ),
            ),
            const SizedBox(width: AppSpacing.s22),
            Expanded(
              flex: 4,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: text,
              ),
            ),
          ],
        ),
      ),
    ]);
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
    final bars = EraBars(entries: entries, spread: !_phone);
    return _card([
      _heading(l.profileEraTitle),
      Text(
        l.profileEraSubtitle,
        style: AppPageText.body(16, color: AppColors.textSecondary),
      ),
      const SizedBox(height: AppSpacing.s12),
      if (_phone) bars else Expanded(child: bars),
      const SizedBox(height: AppSpacing.s12),
      Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s14,
          vertical: AppSpacing.s10,
        ),
        decoration: BoxDecoration(
          color: AppColors.surfaceRaised,
          borderRadius: BorderRadius.circular(AppRadius.input),
        ),
        child: Text.rich(_tip(o), style: AppPageText.body(16)),
      ),
    ]);
  }

  /// The strongest and the weakest era, when at least two have enough rounds.
  TextSpan _tip(ProfileOverview o) {
    final l = _l;
    final ranked = [
      for (final e in o.eras)
        if (e.averageRoundScore != null &&
            e.rounds >= ProfileScreen.minRoundsForTip)
          e,
    ];
    if (ranked.length < 2) return TextSpan(text: l.profileEraGeneric);
    var best = ranked.first;
    var worst = ranked.first;
    for (final e in ranked) {
      if (e.averageRoundScore! > best.averageRoundScore!) best = e;
      if (e.averageRoundScore! < worst.averageRoundScore!) worst = e;
    }
    if (best.eraId == worst.eraId) return TextSpan(text: l.profileEraGeneric);
    return TextSpan(
      children: [
        TextSpan(
          text: l.profileEraBest(l.eraName(best.eraId)),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        TextSpan(text: ' ${l.profileEraWorst(l.eraName(worst.eraId))}'),
      ],
    );
  }

  /// "Serbest · Orta Çağ, Avrupa"; what was left open is not listed.
  String _freeTitle(RecentGame g) {
    final l = _l;
    final filters = g.eraIds.isEmpty
        ? (g.regionId == null ? l.playEraAll : l.regionName(g.regionId))
        : g.regionId == null
        ? l.eraSummary(g.eraIds)
        : l.profileRecentFilters(
            l.eraSummary(g.eraIds),
            l.regionName(g.regionId),
          );
    return l.profileRecentFree(filters);
  }

  Widget _recent(ProfileOverview o) {
    final l = _l;
    final year = ref.read(clockProvider)().toLocal().year;
    String day(DateTime d) =>
        d.year == year ? l.gameOverDateShort(d) : l.gameOverDateLong(d);
    final entries = [
      for (final g in o.recent.take(AppPageSizes.profileRecent))
        RecentGameEntry(
          title: g.isDaily ? l.profileRecentDaily : _freeTitle(g),
          date: day(
            (g.isDaily && g.dailyDate != null
                    ? DateTime.tryParse(g.dailyDate!)
                    : null) ??
                g.finishedAt.toLocal(),
          ),
          score: formatScore(g.totalScore, _lang),
          onTap: () => context.go(AppRoutes.game(g.gameId)),
        ),
    ];
    final list = RecentGamesList(
      entries: entries,
      openLabel: l.profileRecentOpen,
      spread: !_phone,
    );
    return _card([
      _heading(l.profileRecentTitle),
      const SizedBox(height: AppSpacing.s6),
      if (_phone) list else Expanded(child: list),
    ]);
  }

  /// Groups with an equal gap. On a desktop the buttons take the height of
  /// the row up to [AppPageSizes.profileActionMax]; what is left goes to the
  /// gaps between the groups, in equal parts.
  Widget _settings(ProfileState s) {
    final l = _l;
    final phone = _phone;
    final current = ref.watch(localeProvider).languageCode;
    final isAdmin =
        ref.watch(currentAdminStatusProvider).value?.isAdmin ?? false;
    final exportMessage = s.exportError != null
        ? l.messageFor(s.exportError!)
        : s.exportFailed
        ? l.profileExportFailed
        : null;
    Widget action(
      String label,
      VoidCallback? onPressed, {
      bool danger = false,
    }) {
      final button = AppButton(
        label: label,
        size: AppButtonSize.page,
        variant: danger
            ? AppButtonVariant.dangerOutlined
            : AppButtonVariant.outlined,
        height: AppPageSizes.profileAction,
        fontSize: AppPageSizes.buttonOutlineText,
        fullWidth: true,
        fill: !phone,
        onPressed: onPressed,
      );
      return phone
          ? button
          : Flexible(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxHeight: AppPageSizes.profileActionMax,
                ),
                child: SizedBox(height: double.infinity, child: button),
              ),
            );
    }

    final message = exportMessage != null || s.exportDone
        ? Semantics(
            liveRegion: true,
            child: Text(
              exportMessage ?? l.profileExported,
              style: AppPageText.body(
                15,
                color: exportMessage == null
                    ? AppColors.success
                    : AppColors.danger,
              ),
            ),
          )
        : null;
    final delete = action(l.profileDelete, _confirmDelete, danger: true);
    final legal = LegalLinks(
      labels: l.legalLabels(short: true),
      alignment: WrapAlignment.start,
      onOpen: (page) => openLegalPage(ref, page),
    );
    final groups = <Widget>[
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _heading(l.profileSettings),
          const SizedBox(height: AppSpacing.s4),
          Text(
            l.profileLanguage,
            style: AppPageText.body(16, weight: FontWeight.w700),
          ),
          const SizedBox(height: AppSpacing.s6),
          OptionGrid(
            columns: 2,
            semanticLabel: l.profileLanguage,
            children: [
              for (final (code, name) in [
                ('tr', l.profileLanguageTr),
                ('en', l.profileLanguageEn),
              ])
                OptionTile(
                  label: name,
                  selected: current == code,
                  fontSize: 17,
                  minHeight: AppPageSizes.profileTile,
                  onTap: () => _chooseLanguage(code),
                ),
            ],
          ),
        ],
      ),
      action(
        s.exporting ? l.profileExporting : l.profileExport,
        s.exporting ? null : _ctrl.exportData,
      ),
      ?message,
      if (isAdmin) action(l.adminPanelMenu, () => context.go(AppRoutes.admin)),
      action(l.authSignOut, () => signOutToGuest(context)),
      if (phone)
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            delete,
            const SizedBox(height: AppSpacing.s8),
            legal,
          ],
        )
      else ...[
        delete,
        legal,
      ],
    ];
    return _card(spacing: AppSpacing.s10, groups);
  }
}
