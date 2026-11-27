import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_router.dart';
import '../../core/api/game_error.dart';
import '../../core/api/models/identity_models.dart';
import '../../core/auth/return_path.dart';
import '../../core/profile/my_profile_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_sizes.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/widgets/app_button.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/game_error_l10n.dart';
import '../login/login_card.dart';
import 'identity_form.dart';
import 'identity_form_view.dart';

/// `/profil/kimlik?donus=<path>` for the one-time setup (A11.0a).
String profileSetupLocation(String? returnTo) =>
    '${AppRoutes.profileSetup}?donus='
    '${Uri.encodeQueryComponent(sanitizeReturnPath(returnTo))}';

/// One-time "choose your nickname and avatar" step right after an account
/// becomes permanent (A11.0a). Not skippable, but ready to go: the current
/// (automatic) name and the random avatar are filled in, one click
/// confirms them. Guests and accounts that already chose go straight on.
class ProfileSetupScreen extends ConsumerStatefulWidget {
  const ProfileSetupScreen({super.key, this.returnTo});

  /// Raw `donus`; sanitised before use (never this page itself).
  final String? returnTo;

  @override
  ConsumerState<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends ConsumerState<ProfileSetupScreen> {
  bool _leaving = false;
  bool _filled = false;

  String get _target => sanitizeReturnPath(widget.returnTo);

  void _leave(String location) {
    if (_leaving) return;
    _leaving = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.replace(location);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final actor = ref.watch(profileActorProvider);
    final profile = ref.watch(currentMyProfileProvider);

    Widget shell(Widget child) =>
        LoginCardShell(maxWidth: AppSizes.profileSetupCardWidth, child: child);

    if (actor.known && (actor.userId == null || !actor.permanent)) {
      // Guests have no nickname to choose.
      _leave(AppRoutes.play);
      return shell(const SizedBox.shrink());
    }
    if (profile.isLoading || !actor.known) {
      return shell(const Center(child: CircularProgressIndicator()));
    }
    final failure = profile.error;
    if (failure != null) {
      return shell(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l.messageFor(GameError.fromException(failure)),
              style: AppTextStyles.body.copyWith(color: AppColors.danger),
            ),
            const SizedBox(height: AppSpacing.s12),
            AppButton(
              label: l.profileRetry,
              variant: AppButtonVariant.secondary,
              onPressed: () => ref.invalidate(myProfileProvider(actor.userId!)),
            ),
          ],
        ),
      );
    }
    final MyProfile? row = profile.value;
    if (row == null || !row.needsSetup) {
      if (!_leaving) _leave(_target);
      if (row == null) return shell(const SizedBox.shrink());
    }
    // Fill the form once with the server's values (later rebuilds keep
    // what the user typed). Not during build: providers cannot change then.
    if (!_filled) {
      _filled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref
            .read(identityFormProvider.notifier)
            .init(name: row.displayName ?? '', avatarId: row.avatarId);
      });
    }

    return shell(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            child: Text(l.identitySetupTitle, style: AppTextStyles.title2),
          ),
          const SizedBox(height: AppSpacing.s8),
          Text(
            l.identitySetupBody,
            style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.s24),
          IdentityFormView(
            actionLabel: l.identitySetupContinue,
            actionKey: const ValueKey('identity-continue'),
            actionSize: AppButtonSize.large,
            actionFullWidth: true,
            confirmName: true,
            showChanges: false,
            onSaved: (_) => _leave(_target),
          ),
          const SizedBox(height: AppSpacing.s12),
          Text(
            l.identityPublicNote,
            style: AppTextStyles.bodySmall.copyWith(color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}
