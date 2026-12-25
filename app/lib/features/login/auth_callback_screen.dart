import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_router.dart';
import '../../core/auth/auth_error.dart';
import '../../core/auth/login_intent_storage.dart';
import '../../core/auth/return_path.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_page_theme.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/app_button.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/auth_l10n.dart';
import 'login_film_shell.dart';
import 'sign_in_completion.dart';

/// `/giris/donus` (A7.1a): finishes the Google / mail-link redirect exactly
/// once, then replaces itself with the safe return page so no code stays in
/// the address bar or the history.
class AuthCallbackScreen extends ConsumerStatefulWidget {
  const AuthCallbackScreen({super.key});

  @override
  ConsumerState<AuthCallbackScreen> createState() => _AuthCallbackScreenState();
}

class _AuthCallbackScreenState extends ConsumerState<AuthCallbackScreen> {
  bool _started = false;
  AuthError? _error;
  String _returnTo = defaultReturnPath;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Future<void> _run() async {
    if (_started || !mounted) return;
    _started = true;
    // The sign-in, the transfer and the new session must finish even if this
    // page is gone meanwhile: everything after the first await goes through
    // the container, only the navigation / message needs the page.
    final container = ProviderScope.containerOf(context, listen: false);
    final uri = container.read(callbackUriProvider);
    final record = await container.read(loginIntentStorageProvider).take();
    _returnTo = record.returnTo;
    if (!hasAuthParams(uri)) {
      if (mounted) context.replace(loginLocation(_returnTo));
      return;
    }
    try {
      await container
          .read(authServiceProvider)
          .completeCallback(uri, record.intent);
      final target = await finishSignIn(container, record);
      if (mounted) context.replace(target);
    } on AuthError catch (e) {
      if (mounted) {
        setState(() => _error = e);
        _cleanUrl();
      }
    }
  }

  /// The error query (`?error=…&error_description=…`) must not stay in the
  /// address bar; the page keeps showing the error.
  void _cleanUrl() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.replace(AppRoutes.loginCallback);
    });
  }

  Future<void> _signInInstead() async {
    if (_busy) return;
    setState(() => _busy = true);
    // A7.2: the guest session is still the active one right now.
    await ref.read(mergeServiceProvider).prepareTicket();
    if (!mounted) return;
    await ref
        .read(loginIntentStorageProvider)
        .save(
          LoginIntentRecord(intent: LoginIntent.signIn, returnTo: _returnTo),
        );
    if (!mounted) return;
    try {
      await ref
          .read(authServiceProvider)
          .signInWithGoogleInstead(ref.read(authRedirectUrlProvider));
    } on AuthError catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _busy = false;
        });
      }
    }
  }

  void _backToLogin() => context.go(loginLocation(_returnTo));

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final error = _error;
    if (error == null) {
      return LoginFilmShell(
        child: Semantics(
          liveRegion: true,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.accentText,
                ),
              ),
              const SizedBox(width: AppSpacing.s12),
              Flexible(
                child: Text(
                  l.authCallbackWorking,
                  style: AppPageText.body(18, color: AppColors.textSecondary),
                ),
              ),
            ],
          ),
        ),
      );
    }
    final conflict = error.kind == AuthErrorKind.identityConflict;
    return LoginFilmShell(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LoginHeading(conflict ? l.authConflictTitle : l.authFailedTitle),
          const SizedBox(height: AppSpacing.s14),
          Text(
            conflict ? l.authConflictBody : l.messageForAuth(error),
            style: AppPageText.body(18, color: AppColors.textSecondary),
          ),
          if (conflict) ...[
            const SizedBox(height: AppSpacing.s12),
            Text(
              l.authConflictWarning,
              style: AppPageText.body(16, weight: FontWeight.w600),
            ),
            const SizedBox(height: AppSpacing.s20),
            AppButton(
              label: l.authConflictSignIn,
              size: AppButtonSize.page,
              height: AppPageSizes.loginButton,
              fontSize: 25,
              fullWidth: true,
              onPressed: _busy ? null : _signInInstead,
            ),
            const SizedBox(height: AppSpacing.s8),
            AppButton(
              label: l.authConflictCancel,
              variant: AppButtonVariant.outlined,
              size: AppButtonSize.page,
              height: AppPageSizes.loginGuest,
              fontSize: 22,
              fullWidth: true,
              onPressed: _backToLogin,
            ),
          ] else ...[
            const SizedBox(height: AppSpacing.s20),
            AppButton(
              label: l.authBackToLogin,
              size: AppButtonSize.page,
              height: AppPageSizes.loginButton,
              fontSize: 25,
              fullWidth: true,
              onPressed: _backToLogin,
            ),
          ],
        ],
      ),
    );
  }
}
