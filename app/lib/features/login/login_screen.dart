import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/auth/auth_error.dart';
import '../../core/auth/return_path.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_page_theme.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_sizes.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/row_or_filled_column.dart';
import '../../core/widgets/film_header.dart';
import '../../core/widgets/legal_links.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/auth_l10n.dart';
import '../../l10n/legal_labels_l10n.dart';
import '../game_over/open_legal_page.dart';
import 'login_controller.dart';
import 'login_film_shell.dart';

/// `/giris` (A7.1a): Google, e-mail code (A12.6), guest. [returnTo] is the
/// untrusted `?donus=` value; it is sanitised before any use.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.returnTo, this.reauth = false});

  final String? returnTo;

  /// `?dogrula=1` (A7.3): a signed-in permanent account signs in again (for a
  /// sensitive action). Ignored for a guest or when nobody is signed in.
  final bool reauth;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final TextEditingController _email = TextEditingController();
  final TextEditingController _account = TextEditingController();
  final TextEditingController _code = TextEditingController();
  final FocusNode _codeFocus = FocusNode();
  late final String _returnTo = sanitizeReturnPath(widget.returnTo);
  bool _leaving = false;

  @override
  void dispose() {
    _email.dispose();
    _account.dispose();
    _code.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  void _leave() {
    if (_leaving) return;
    _leaving = true;
    context.go(_returnTo);
  }

  /// After a mail was asked for here (not after a reload): straight to typing.
  Future<void> _thenTypeCode(Future<void> sending) async {
    await sending;
    if (!mounted) return;
    // A failed "Tekrar gönder" leaves the old code valid: keep what is typed.
    final s = ref.read(loginControllerProvider);
    if (s.phase != LoginPhase.sent || s.error != null) return;
    _code.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _codeFocus.requestFocus();
    });
  }

  Future<void> _verify() async {
    final target = await ref
        .read(loginControllerProvider.notifier)
        .verifyCode(_code.text);
    if (!mounted) return;
    if (target != null) {
      _leaving = true;
      context.go(target);
      return;
    }
    // Only a refused code is thrown away; after a server or network problem
    // the same one can be sent again.
    final error = ref.read(loginControllerProvider).error;
    if (error?.kind == AuthErrorKind.invalidCode) _code.clear();
    _codeFocus.requestFocus();
  }

  void _otherWay() {
    _code.clear();
    ref.read(loginControllerProvider.notifier).useOtherAddress();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final s = ref.watch(loginControllerProvider);
    final ctrl = ref.read(loginControllerProvider.notifier);
    final snap = ref.watch(authSnapshotProvider).value;
    final isGuest = snap?.isAnonymous ?? false;

    final reauth = widget.reauth && snap != null && !snap.isAnonymous;
    final ownEmail = reauth ? (snap.email ?? '') : '';

    // A permanent account has nothing to do here (unless it re-authenticates).
    // While a code is being checked the new session shows up before the games
    // are handed over: [_verify] leaves when that is done.
    if (snap != null && !snap.isAnonymous && !reauth && !s.verifying) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _leave();
      });
      return LoginFilmShell(child: Text(l.loginAlreadySignedIn, style: _body));
    }

    final sending = s.phase == LoginPhase.sending;
    final sent = s.phase == LoginPhase.sent;
    final locked = sending || s.cooldownSeconds > 0;
    final sendLabel = sending
        ? l.loginSending
        : s.cooldownSeconds > 0
        ? l.loginSendCooldown(s.cooldownSeconds)
        : l.loginSend;
    final error = s.error == null ? null : l.messageForAuth(s.error!);
    final fieldError = s.invalidEmail ? l.loginEmailInvalid : error;

    return LoginFilmShell(
      onClose: _leave,
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            l.loginLegal,
            style: AppPageText.body(14, color: AppColors.textSecondary),
          ),
          LegalLinks(
            labels: l.legalLabels(short: isPhonePage(context)),
            alignment: WrapAlignment.start,
            onOpen: (page) => openLegalPage(ref, page),
          ),
        ],
      ),
      child: AutofillGroup(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LoginHeading(reauth ? l.loginReauthTitle : l.loginTitle),
            if (reauth) ...[_gap, Text(l.loginReauthBody, style: _body)],
            if (!sent) ...[
              _gap,
              AppButton(
                label: l.loginGoogle,
                variant: AppButtonVariant.dark,
                size: AppButtonSize.page,
                height: AppPageSizes.loginButton,
                fontSize: 25,
                fullWidth: true,
                onPressed: s.googleBusy || sending
                    ? null
                    : () => reauth
                          ? ctrl.reauthGoogle(_returnTo)
                          : ctrl.google(_returnTo),
              ),
            ],
            if (!reauth || ownEmail.isNotEmpty) ...[
              if (!sent) ...[_gap, _OrDivider(label: l.loginOr)],
              _gap,
              if (sent)
                _SentBox(
                  title: l.loginSentTitle,
                  body: l.loginSentBody(s.pending?.email ?? ''),
                  children: [
                    AppTextField(
                      key: const ValueKey('login-code'),
                      label: l.loginCodeLabel,
                      large: true,
                      controller: _code,
                      focusNode: _codeFocus,
                      errorText: s.codeIncomplete
                          ? l.loginCodeIncomplete
                          : error,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.oneTimeCode],
                      // "123 456" can be pasted as it is.
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(loginCodeLength),
                      ],
                      onChanged: (_) => ctrl.codeEdited(),
                      onSubmitted: (_) => _verify(),
                    ),
                    _gap,
                    AppButton(
                      key: const ValueKey('login-code-submit'),
                      label: s.verifying
                          ? l.loginCodeChecking
                          : l.loginCodeSubmit,
                      size: AppButtonSize.page,
                      height: AppPageSizes.loginButton,
                      fontSize: 26,
                      fullWidth: true,
                      onPressed:
                          s.verifying || s.resending || s.codeLockSeconds > 0
                          ? null
                          : _verify,
                    ),
                    _gap,
                    RowOrFilledColumn(
                      spacing: AppSpacing.s8,
                      children: [
                        AppButton(
                          label: s.resending
                              ? l.loginSending
                              : s.cooldownSeconds > 0
                              ? l.loginSendCooldown(s.cooldownSeconds)
                              : l.loginResend,
                          variant: AppButtonVariant.outlined,
                          size: AppButtonSize.nav,
                          fullWidth: true,
                          onPressed:
                              s.resending ||
                                  s.verifying ||
                                  s.cooldownSeconds > 0
                              ? null
                              : () => _thenTypeCode(ctrl.resend()),
                        ),
                        AppButton(
                          label: reauth ? l.loginCodeBack : l.loginUseOther,
                          variant: AppButtonVariant.outlined,
                          size: AppButtonSize.nav,
                          fullWidth: true,
                          onPressed: s.resending || s.verifying
                              ? null
                              : _otherWay,
                        ),
                      ],
                    ),
                  ],
                )
              else ...[
                AppTextField(
                  label: l.loginEmailLabel,
                  large: true,
                  controller: reauth ? (_account..text = ownEmail) : _email,
                  hintText: l.loginEmailHint,
                  errorText: fieldError,
                  enabled: !sending && !reauth,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.send,
                  autofillHints: const [AutofillHints.email],
                  inputFormatters: [LengthLimitingTextInputFormatter(254)],
                  onSubmitted: (v) => _thenTypeCode(
                    reauth
                        ? ctrl.reauthEmail(_returnTo)
                        : ctrl.sendEmail(v, _returnTo),
                  ),
                ),
                _gap,
                AppButton(
                  label: sendLabel,
                  size: AppButtonSize.page,
                  height: AppPageSizes.loginButton,
                  fontSize: 26,
                  fullWidth: true,
                  onPressed: locked
                      ? null
                      : () => _thenTypeCode(
                          reauth
                              ? ctrl.reauthEmail(_returnTo)
                              : ctrl.sendEmail(_email.text, _returnTo),
                        ),
                ),
                _gap,
                Text(
                  isGuest && !reauth
                      ? '${l.loginNoPassword} ${l.loginGuestEmailNote}'
                      : l.loginNoPassword,
                  style: _body,
                ),
              ],
            ],
            if (!reauth) ...[
              _gap,
              AppButton(
                label: l.loginGuest,
                variant: AppButtonVariant.outlined,
                size: AppButtonSize.page,
                height: AppPageSizes.loginGuest,
                fontSize: 22,
                fullWidth: true,
                onPressed: _leave,
              ),
            ],
          ],
        ),
      ),
    );
  }

  static const _gap = SizedBox(height: AppSpacing.s12);
  static final _body = AppPageText.body(16, color: AppColors.textSecondary);
}

class _OrDivider extends StatelessWidget {
  const _OrDivider({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    const line = Expanded(
      child: Divider(
        height: AppSizes.borderWidth,
        thickness: AppSizes.borderWidth,
        color: AppColors.border,
      ),
    );
    return Row(
      children: [
        line,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12),
          child: Text(
            label,
            style: AppPageText.body(
              16,
              weight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        line,
      ],
    );
  }
}

class _SentBox extends StatelessWidget {
  const _SentBox({
    required this.title,
    required this.body,
    required this.children,
  });

  final String title;
  final String body;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.s18),
      decoration: BoxDecoration(
        color: AppColors.surfaceRaised,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          width: AppSizes.borderWidth,
          color: AppColors.borderStrong,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Announced when it appears; the field below speaks for itself.
          Semantics(
            liveRegion: true,
            container: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      LucideIcons.check,
                      size: AppSizes.icon18,
                      color: AppColors.success,
                    ),
                    const SizedBox(width: AppSpacing.s8),
                    Flexible(
                      child: Text(title, style: AppPageText.display(24)),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.s8),
                Text(
                  body,
                  style: AppPageText.body(16, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.s12),
          ...children,
        ],
      ),
    );
  }
}
