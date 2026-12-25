import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/auth/auth_gateway.dart' show AuthFailure;
import '../core/captcha/captcha_provider.dart';
import '../core/providers.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_spacing.dart';
import '../core/theme/app_text_styles.dart';
import '../core/widgets/app_button.dart';
import '../l10n/app_localizations.dart';

/// Builds [child] only once a session exists: with none, an anonymous one is
/// opened first (loading spinner meanwhile), so no screen sends a data request
/// without it. If that fails (rate limit, network, CAPTCHA) a full-page message
/// with "Try again" is shown; the raw error is never displayed.
/// Plain text for a failed start-up sign-in; a failed security check has its
/// own message (the blocked-script case hints at ad blockers). Never raw.
String _messageFor(AppLocalizations l, Object? error) {
  final cause = error is AuthFailure ? error.cause : error;
  if (cause is CaptchaException) {
    return cause.kind == CaptchaFailure.scriptLoad
        ? l.captchaScriptBlocked
        : l.captchaFailedMessage;
  }
  return l.sessionErrorMessage;
}

class SessionGate extends ConsumerWidget {
  const SessionGate({super.key, required this.child, this.loading});

  final Widget child;

  /// Shown while the session opens; default: a spinner.
  final WidgetBuilder? loading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    // After an invalidate (sign-out, login) the previous value stays until the
    // new one is ready, so the page does not blank out.
    if (session.hasValue) return child;
    if (session.hasError) {
      final l = AppLocalizations.of(context);
      return Scaffold(
        backgroundColor: AppColors.background,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.s24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _messageFor(l, session.error),
                    textAlign: TextAlign.center,
                    style: AppTextStyles.body.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.s20),
                AppButton(
                  label: l.sessionRetry,
                  onPressed: () => ref.invalidate(sessionProvider),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (loading case final build?) return build(context);
    return const Scaffold(
      backgroundColor: AppColors.background,
      body: Center(child: CircularProgressIndicator()),
    );
  }
}
