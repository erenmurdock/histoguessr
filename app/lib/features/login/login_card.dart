import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_opacity.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_sizes.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/app_icon_button.dart';
import 'login_backdrop.dart';

/// Full-screen backdrop with the login card in the middle (shared by the
/// login and the redirect pages). [onClose] adds the 44 px close button.
class LoginCardShell extends StatelessWidget {
  const LoginCardShell({
    super.key,
    required this.child,
    this.onClose,
    this.closeLabel = '',
    this.maxWidth = AppSizes.loginCardMaxWidth,
  });

  final Widget child;
  final VoidCallback? onClose;
  final String closeLabel;

  /// Card width limit (the admin MFA card is wider than the login card).
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      // The soft keyboard shrinks the body; the card scrolls inside it (A9.1b).
      resizeToAvoidBottomInset: true,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const LoginBackdrop(),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.s16),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(AppRadius.r20),
                      border: Border.all(
                        width: AppSizes.borderWidth,
                        color: AppColors.border,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.shadow.withValues(
                            alpha: AppOpacity.panelShadow,
                          ),
                          blurRadius: AppSizes.guessMapPanelShadowBlur,
                        ),
                      ],
                    ),
                    child: Stack(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(AppSpacing.s36),
                          child: child,
                        ),
                        if (onClose != null)
                          Positioned(
                            top: AppSpacing.s12,
                            right: AppSpacing.s12,
                            child: AppIconButton(
                              icon: LucideIcons.x,
                              semanticLabel: closeLabel,
                              variant: AppIconButtonVariant.outline,
                              onPressed: onClose,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
