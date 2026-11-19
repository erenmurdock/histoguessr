import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_router.dart';
import '../../core/api/game_error.dart';
import '../../core/auth/mfa_models.dart';
import '../../core/auth/mfa_service.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_sizes.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/auth_header_action.dart';
import '../../core/widgets/copyable_secret.dart';
import '../../core/widgets/qr_code_box.dart';
import '../../l10n/admin_l10n.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/game_error_l10n.dart';
import '../login/login_card.dart';
import 'admin_gate.dart';
import 'admin_providers.dart';

/// Seconds the form stays locked after the server's "too many attempts".
const int adminMfaLockSeconds = 30;

/// `/admin/mfa` (A8.1b): TOTP enrolment (QR code + secret + code) or, for an
/// admin who already has a factor, just the code. What to show comes from the
/// admin status, not from the address. Only a convenience: the server checks
/// the role and aal2 on every admin call.
class AdminMfaScreen extends ConsumerStatefulWidget {
  const AdminMfaScreen({super.key});

  @override
  ConsumerState<AdminMfaScreen> createState() => _AdminMfaScreenState();
}

class _AdminMfaScreenState extends ConsumerState<AdminMfaScreen> {
  final TextEditingController _code = TextEditingController();
  final FocusNode _codeFocus = FocusNode();

  /// The secret of the running enrolment; memory only, dropped on success.
  MfaEnrollment? _enrollment;
  bool _starting = false;
  MfaError? _setupError;

  bool _busy = false;
  MfaError? _error;
  int _lockLeft = 0;
  Timer? _lockTimer;
  String? _redirected;

  /// Set when the user chose to sign out: the sign-out sends them to the
  /// game, the signed-out state must not also redirect them.
  bool _leaving = false;

  @override
  void dispose() {
    _lockTimer?.cancel();
    _code.dispose();
    _codeFocus.dispose();
    _enrollment = null;
    super.dispose();
  }

  void _go(String target) {
    if (_leaving || _redirected == target) return;
    _redirected = target;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.go(target);
    });
  }

  void _startEnrollment() {
    // A failed start waits for the user's "Try again" (no silent retry loop).
    if (_starting || _enrollment != null || _setupError != null) return;
    _starting = true;
    _setupError = null;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      try {
        final e = await ref.read(mfaServiceProvider).startEnrollment();
        if (!mounted) return;
        setState(() {
          _enrollment = e;
          _starting = false;
        });
      } on Object catch (e) {
        if (!mounted) return;
        setState(() {
          _setupError = MfaError.from(e);
          _starting = false;
        });
      }
    });
  }

  void _retrySetup() => setState(() {
    _setupError = null;
    _starting = false;
  });

  void _lock() {
    _lockTimer?.cancel();
    setState(() => _lockLeft = adminMfaLockSeconds);
    _lockTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _lockLeft = _lockLeft > 0 ? _lockLeft - 1 : 0);
      if (_lockLeft == 0) t.cancel();
    });
  }

  Future<void> _submit({required bool enrolling}) async {
    if (_busy || _lockLeft > 0) return;
    final code = _code.text.trim();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final service = ref.read(mfaServiceProvider);
      final String? factorId = enrolling
          ? _enrollment?.factorId
          : await service.verifiedFactorId();
      if (factorId == null) {
        // No factor to verify against: re-read the status and start over.
        if (!mounted) return;
        setState(() => _busy = false);
        invalidateAdminProviders(ref);
        return;
      }
      await service.verify(factorId, code);
      if (!mounted) return;
      _enrollment = null;
      _code.clear();
      setState(() => _busy = false);
      // Same user, new assurance level: read the status again, then go in.
      invalidateAdminProviders(ref);
      _go(AppRoutes.admin);
    } on Object catch (e) {
      if (!mounted) return;
      final err = MfaError.from(e);
      setState(() {
        _busy = false;
        _error = err;
      });
      if (err.kind == MfaErrorKind.rateLimited) _lock();
      if (err.kind == MfaErrorKind.invalidCode) {
        _code.clear();
        _codeFocus.requestFocus();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final status = ref.watch(currentAdminStatusProvider);
    final closeToGame = AppRoutes.play;

    Widget shell(Widget child) =>
        LoginCardShell(maxWidth: AppSizes.adminMfaCardMaxWidth, child: child);

    if (status.isLoading) {
      return shell(const Center(child: CircularProgressIndicator()));
    }
    final failure = status.error;
    if (failure != null) {
      return shell(
        _Message(
          text: l.messageFor(GameError.fromException(failure)),
          actionLabel: l.adminRetry,
          onAction: () => invalidateAdminProviders(ref),
        ),
      );
    }
    final decision = adminGateDecision(status.value);
    switch (decision) {
      case AdminGateDecision.notAdmin:
        _go(AppRoutes.home);
        return shell(const SizedBox.shrink());
      case AdminGateDecision.allow:
        _go(AppRoutes.admin);
        return shell(const SizedBox.shrink());
      case AdminGateDecision.mfaEnroll:
        _redirected = null;
        _startEnrollment();
      case AdminGateDecision.mfaVerify:
        _redirected = null;
    }
    final enrolling = decision == AdminGateDecision.mfaEnroll;

    if (enrolling && _setupError != null) {
      return shell(
        _Message(
          text: '${l.adminMfaSetupFailed} ${l.messageForMfa(_setupError!)}',
          actionLabel: l.adminRetry,
          onAction: _retrySetup,
        ),
      );
    }
    if (enrolling && _enrollment == null) {
      return shell(
        Semantics(
          liveRegion: true,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(
                width: AppSizes.icon18,
                height: AppSizes.icon18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: AppSpacing.s12),
              Text(
                l.adminMfaPreparing,
                style: AppTextStyles.body.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final locked = _lockLeft > 0;
    final errorText = locked
        ? l.adminMfaLocked(_lockLeft)
        : (_error == null ? null : l.messageForMfa(_error!));

    return shell(
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              enrolling ? l.adminMfaEnrollTitle : l.adminMfaVerifyTitle,
              style: AppTextStyles.title2,
            ),
          ),
          const SizedBox(height: AppSpacing.s10),
          Text(
            enrolling ? l.adminMfaEnrollBody : l.adminMfaVerifyBody,
            style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
          ),
          if (enrolling && _enrollment != null) ...[
            const SizedBox(height: AppSpacing.s20),
            _EnrollmentBlock(
              enrollment: _enrollment!,
              qrLabel: l.adminMfaQrSemantic,
              secretLabel: l.adminMfaSecretLabel,
              copyLabel: l.adminMfaCopy,
              copiedMessage: l.adminMfaCopied,
            ),
          ],
          const SizedBox(height: AppSpacing.s20),
          AppTextField(
            label: l.adminMfaCodeLabel,
            controller: _code,
            focusNode: _codeFocus,
            hintText: '123456',
            errorText: errorText,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            onSubmitted: (_) => _submit(enrolling: enrolling),
          ),
          const SizedBox(height: AppSpacing.s18),
          AppButton(
            label: _busy ? l.adminMfaChecking : l.adminMfaSubmit,
            size: AppButtonSize.large,
            fullWidth: true,
            onPressed: _busy || locked
                ? null
                : () => _submit(enrolling: enrolling),
          ),
          const SizedBox(height: AppSpacing.s12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: AppSpacing.s8,
            children: [
              AppButton(
                label: l.authSignOut,
                variant: AppButtonVariant.text,
                size: AppButtonSize.small,
                onPressed: () {
                  _leaving = true;
                  signOutToGuest(context, ref);
                },
              ),
              AppButton(
                label: l.adminBackToGame,
                variant: AppButtonVariant.text,
                size: AppButtonSize.small,
                onPressed: () => context.go(closeToGame),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EnrollmentBlock extends StatelessWidget {
  const _EnrollmentBlock({
    required this.enrollment,
    required this.qrLabel,
    required this.secretLabel,
    required this.copyLabel,
    required this.copiedMessage,
  });

  final MfaEnrollment enrollment;
  final String qrLabel;
  final String secretLabel;
  final String copyLabel;
  final String copiedMessage;

  @override
  Widget build(BuildContext context) {
    final qr = QrCodeBox(data: enrollment.uri, semanticLabel: qrLabel);
    final secret = CopyableSecret(
      label: secretLabel,
      value: enrollment.secret,
      copyLabel: copyLabel,
      copiedMessage: copiedMessage,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < AppSizes.adminMfaStackBreakpoint) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: qr),
              const SizedBox(height: AppSpacing.s16),
              secret,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            qr,
            const SizedBox(width: AppSpacing.s20),
            Expanded(child: secret),
          ],
        );
      },
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.text,
    required this.actionLabel,
    required this.onAction,
  });

  final String text;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Semantics(
        liveRegion: true,
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
        ),
      ),
      const SizedBox(height: AppSpacing.s16),
      AppButton(label: actionLabel, onPressed: onAction),
    ],
  );
}
