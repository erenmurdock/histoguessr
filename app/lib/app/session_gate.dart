import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
class SessionGate extends ConsumerWidget {
  const SessionGate({super.key, required this.child});

  final Widget child;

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
                    l.sessionErrorMessage,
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
    return const Scaffold(
      backgroundColor: AppColors.background,
      body: Center(child: CircularProgressIndicator()),
    );
  }
}
