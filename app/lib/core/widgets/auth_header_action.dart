import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_router.dart';
import '../../l10n/app_localizations.dart';
import '../auth/return_path.dart';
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
/// initial as an avatar with a menu ("Sign out"; "Profile" arrives in A7.3).
/// Shows nothing until the session is known or when there is no router.
class AuthHeaderAction extends ConsumerWidget {
  const AuthHeaderAction({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snap = ref.watch(authSnapshotProvider).value;
    final router = GoRouter.maybeOf(context);
    if (snap == null || router == null) return const SizedBox.shrink();
    final l = AppLocalizations.of(context);
    if (snap.isAnonymous) {
      return AppButton(
        label: l.authSignIn,
        variant: AppButtonVariant.secondary,
        size: AppButtonSize.small,
        onPressed: () => router.go(
          loginLocation(router.routeInformationProvider.value.uri.path),
        ),
      );
    }
    return _AccountMenu(initial: snap.initial);
  }
}

class _AccountMenu extends ConsumerWidget {
  const _AccountMenu({required this.initial});

  final String initial;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    return MenuAnchor(
      style: MenuStyle(
        backgroundColor: const WidgetStatePropertyAll(AppColors.surfaceRaised),
        side: const WidgetStatePropertyAll(
          BorderSide(color: AppColors.borderStrong),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.r12),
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
          onPressed: () => signOutToGuest(context, ref),
          child: Text(l.authSignOut),
        ),
      ],
      builder: (context, controller, child) => AvatarButton(
        initials: initial,
        semanticLabel: l.authMenuLabel,
        active: controller.isOpen,
        onTap: () => controller.isOpen ? controller.close() : controller.open(),
      ),
    );
  }
}

/// Signs out, starts a new guest session and goes to the play page.
Future<void> signOutToGuest(BuildContext context, WidgetRef ref) async {
  final router = GoRouter.of(context);
  try {
    await ref.read(authServiceProvider).signOutToGuest();
  } on Object {
    // The local session is gone either way; the guest session is created
    // lazily by the next screen.
  }
  ref.invalidate(sessionProvider);
  router.go(AppRoutes.play);
}
