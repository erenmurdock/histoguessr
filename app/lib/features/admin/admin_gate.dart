import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_router.dart';
import '../../core/api/game_error.dart';
import '../../core/api/models/admin_models.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/widgets/app_button.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/game_error_l10n.dart';
import 'admin_providers.dart';

/// Where the admin area sends a visitor (A8.1b). Only a convenience: every
/// admin RPC checks the role and the MFA level on the server.
enum AdminGateDecision {
  /// Admin with a verified factor and an aal2 session.
  allow,

  /// Admin without a verified TOTP factor: enrol one.
  mfaEnroll,

  /// Admin with a factor but a session below aal2: enter the code.
  mfaVerify,

  /// Not an admin (guest, signed out, ordinary account): leave.
  notAdmin,
}

AdminGateDecision adminGateDecision(AdminStatus? status) {
  if (status == null || !status.isAdmin) return AdminGateDecision.notAdmin;
  if (!status.mfaEnrolled) return AdminGateDecision.mfaEnroll;
  if (!status.isAal2) return AdminGateDecision.mfaVerify;
  return AdminGateDecision.allow;
}

/// The route an admin who is not yet allowed in belongs on; null = stay.
String? adminGateRedirect(AdminGateDecision decision) => switch (decision) {
  AdminGateDecision.allow => null,
  AdminGateDecision.mfaEnroll ||
  AdminGateDecision.mfaVerify => AppRoutes.adminMfa,
  AdminGateDecision.notAdmin => AppRoutes.home,
};

/// Builds [child] only for an admin whose session is MFA-verified; everyone
/// else is redirected. While the status loads (also while it reloads after
/// the MFA step) a spinner shows, so a stale answer never decides.
class AdminGate extends ConsumerStatefulWidget {
  const AdminGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AdminGate> createState() => _AdminGateState();
}

class _AdminGateState extends ConsumerState<AdminGate> {
  String? _redirected;

  void _go(String target) {
    if (_redirected == target) return;
    _redirected = target;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.go(target);
    });
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(currentAdminStatusProvider);
    if (status.isLoading) return const _GateSpinner();
    final error = status.error;
    if (error != null) {
      final l = AppLocalizations.of(context);
      return _GateMessage(
        text: l.messageFor(GameError.fromException(error)),
        retryLabel: l.adminRetry,
        onRetry: () => invalidateAdminProviders(ref),
      );
    }
    final target = adminGateRedirect(adminGateDecision(status.value));
    if (target == null) {
      _redirected = null;
      return widget.child;
    }
    _go(target);
    return const _GateSpinner();
  }
}

class _GateSpinner extends StatelessWidget {
  const _GateSpinner();

  @override
  Widget build(BuildContext context) => const Scaffold(
    backgroundColor: AppColors.background,
    body: Center(child: CircularProgressIndicator()),
  );
}

class _GateMessage extends StatelessWidget {
  const _GateMessage({
    required this.text,
    required this.retryLabel,
    required this.onRetry,
  });

  final String text;
  final String retryLabel;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Scaffold(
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
                text,
                textAlign: TextAlign.center,
                style: AppTextStyles.body.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.s20),
            AppButton(label: retryLabel, onPressed: onRetry),
          ],
        ),
      ),
    ),
  );
}
