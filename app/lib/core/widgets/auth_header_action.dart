import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_router.dart';
import '../../l10n/app_localizations.dart';
import '../auth/merge_service.dart';
import '../auth/return_path.dart';
import '../profile/my_profile_providers.dart';
import '../../features/admin/admin_providers.dart';
import '../providers.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'app_button.dart';
import 'avatar_button.dart';

/// Top-bar account control (A7.1a): a guest gets "Sign in" (to `/giris` with
/// the current page as the return address), a permanent account gets its
/// initial as an avatar with a menu ("Profile", "Sign out"). With [active]
/// (the profile page) the avatar is filled with the accent colour.
/// Shows nothing until the session is known or when there is no router.
class AuthHeaderAction extends ConsumerStatefulWidget {
  const AuthHeaderAction({super.key, this.active = false, this.onDark = false});

  /// On the film top bar (A12.4b).
  final bool onDark;

  final bool active;

  @override
  ConsumerState<AuthHeaderAction> createState() => _AuthHeaderActionState();
}

class _AuthHeaderActionState extends ConsumerState<AuthHeaderAction> {
  @override
  void initState() {
    super.initState();
    // A7.2: the page after sign-in shows the transfer result once.
    ref.listenManual(
      mergeOutcomeProvider,
      (_, outcome) => _announce(outcome),
      fireImmediately: true,
    );
    // A7.3: "your account was deleted", once.
    ref.listenManual(
      accountNoticeProvider,
      (_, notice) => _announceNotice(notice),
      fireImmediately: true,
    );
  }

  void _announceNotice(AccountNotice? notice) {
    if (notice == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ref.read(accountNoticeProvider) == null) return;
      ref.read(accountNoticeProvider.notifier).set(null);
      final l = AppLocalizations.of(context);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: switch (notice) {
            AccountNotice.deleted => Text(l.accountDeleted),
          },
        ),
      );
    });
  }

  void _announce(MergeOutcome? outcome) {
    if (outcome == null || outcome is MergeNone) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Consumed by the first header that shows it.
      if (ref.read(mergeOutcomeProvider) == null) return;
      ref.read(mergeOutcomeProvider.notifier).set(null);
      final l = AppLocalizations.of(context);
      final text = switch (outcome) {
        MergeMoved(:final movedGames, :final skippedDaily) =>
          skippedDaily
              ? '${l.mergeMoved(movedGames)} ${l.mergeSkippedDaily}'
              : l.mergeMoved(movedGames),
        _ => l.mergeFailed,
      };
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(text)));
    });
  }

  @override
  Widget build(BuildContext context) {
    final snap = ref.watch(authSnapshotProvider).value;
    final router = GoRouter.maybeOf(context);
    if (snap == null || router == null) return const SizedBox.shrink();
    final l = AppLocalizations.of(context);
    if (snap.isAnonymous) {
      return AppButton(
        label: l.authSignIn,
        variant: widget.onDark
            ? AppButtonVariant.outlineDark
            : AppButtonVariant.secondary,
        size: widget.onDark ? AppButtonSize.nav : AppButtonSize.small,
        onPressed: () => router.go(
          loginLocation(router.routeInformationProvider.value.uri.path),
        ),
      );
    }
    return _AccountMenu(
      initial: snap.initial,
      active: widget.active,
      onDark: widget.onDark,
    );
  }
}

class _AccountMenu extends ConsumerWidget {
  const _AccountMenu({
    required this.initial,
    required this.active,
    required this.onDark,
  });

  final bool onDark;

  final String initial;
  final bool active;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    // Guests never reach here, so only permanent accounts ask the server.
    final isAdmin =
        ref.watch(currentAdminStatusProvider).value?.isAdmin ?? false;
    // A11.0a: the chosen avatar; the initial until it is known.
    final avatarId = ref.watch(currentMyProfileProvider).value?.avatarId;
    return MenuAnchor(
      style: MenuStyle(
        backgroundColor: const WidgetStatePropertyAll(AppColors.surfaceRaised),
        side: const WidgetStatePropertyAll(
          BorderSide(color: AppColors.borderStrong),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.card),
          ),
        ),
      ),
      menuChildren: [
        MenuItemButton(
          style: MenuItemButton.styleFrom(
            foregroundColor: AppColors.textPrimary,
            minimumSize: const Size(160, AppSizes.minTouchTarget),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
            textStyle: AppTextStyles.label,
          ),
          onPressed: () => context.go(AppRoutes.profile),
          child: Text(l.authProfile),
        ),
        if (isAdmin)
          MenuItemButton(
            style: MenuItemButton.styleFrom(
              foregroundColor: AppColors.textPrimary,
              minimumSize: const Size(160, AppSizes.minTouchTarget),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
              textStyle: AppTextStyles.label,
            ),
            onPressed: () => context.go(AppRoutes.admin),
            child: Text(l.adminPanelMenu),
          ),
        MenuItemButton(
          style: MenuItemButton.styleFrom(
            foregroundColor: AppColors.textPrimary,
            minimumSize: const Size(160, AppSizes.minTouchTarget),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
            textStyle: AppTextStyles.label,
          ),
          onPressed: () => signOutToGuest(context),
          child: Text(l.authSignOut),
        ),
      ],
      builder: (context, controller, child) => AvatarButton(
        initials: initial,
        avatarId: avatarId,
        semanticLabel: l.authMenuLabel,
        active: active || controller.isOpen,
        onDark: onDark,
        onTap: () => controller.isOpen ? controller.close() : controller.open(),
      ),
    );
  }
}

/// Signs out, starts a new guest session and goes to the play page.
///
/// The calling widget is usually gone before this finishes (the account menu
/// disappears as soon as the session ends), so the container and the router
/// are taken BEFORE the first await and used instead of the widget
/// afterwards: the sign-out always completes.
Future<void> signOutToGuest(BuildContext context) async {
  final router = GoRouter.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  try {
    await container.read(authServiceProvider).signOutToGuest();
  } on Object {
    // The local session is gone either way; the guest session is created
    // lazily by the next screen.
  }
  // Admin data needs no explicit reset here (A8.1b): it is keyed by user id
  // and auto-disposed, so the next account can never see it (session tests).
  container.invalidate(sessionProvider);
  router.go(AppRoutes.play);
}
