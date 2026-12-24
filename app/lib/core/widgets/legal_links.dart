import 'package:flutter/material.dart';

import '../legal/legal_page.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'interactive_surface.dart';

/// Labels of [LegalLinks] (from l10n, see `AppLocalizations.legalLabels`).
class LegalLabels {
  const LegalLabels({
    required this.terms,
    required this.privacy,
    required this.kvkk,
    required this.newTab,
    this.kvkkLead,
  });

  final String terms;
  final String privacy;
  final String kvkk;

  /// Appended to every link's semantics label ("opens in a new tab").
  final String newTab;

  /// When set, the KVKK notice is not part of the first row: it stands on its
  /// own line after this lead-in ("Information about your data: ...").
  final String? kvkkLead;
}

/// Links to the static legal pages. Each link is a 44 px tall touch target
/// with the keyboard focus ring of [InteractiveSurface]; [onOpen] opens the
/// page (a new tab, see `openLegalPage`).
class LegalLinks extends StatelessWidget {
  const LegalLinks({
    super.key,
    required this.labels,
    required this.onOpen,
    this.alignment = WrapAlignment.center,
  });

  final LegalLabels labels;
  final void Function(LegalPage page) onOpen;
  final WrapAlignment alignment;

  Widget _link(LegalPage page, String text) {
    return InteractiveSurface(
      key: ValueKey('legal-link-${page.name}'),
      semanticLabel: '$text, ${labels.newTab}',
      onTap: () => onOpen(page),
      role: SurfaceRole.link,
      radius: AppRadius.small,
      focusRingInset: const EdgeInsets.symmetric(vertical: 10),
      builder: (context, hovered) => Padding(
        padding: const EdgeInsets.symmetric(
          vertical: AppSpacing.s12,
          horizontal: AppSpacing.s6,
        ),
        child: Text(
          text,
          style: AppTextStyles.bodySmall.copyWith(
            fontWeight: FontWeight.w600,
            color: hovered ? AppColors.accentText : AppColors.textSecondary,
            decoration: TextDecoration.underline,
            decorationColor: hovered
                ? AppColors.accentText
                : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lead = labels.kvkkLead;
    final main = [
      _link(LegalPage.terms, labels.terms),
      _link(LegalPage.privacy, labels.privacy),
      if (lead == null) _link(LegalPage.kvkk, labels.kvkk),
    ];
    final column = alignment == WrapAlignment.start
        ? CrossAxisAlignment.start
        : CrossAxisAlignment.center;
    return Column(
      crossAxisAlignment: column,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          alignment: alignment,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.s8,
          children: main,
        ),
        if (lead != null)
          Wrap(
            alignment: alignment,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.s6,
            children: [
              Text(
                lead,
                style: AppTextStyles.caption.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
              _link(LegalPage.kvkk, labels.kvkk),
            ],
          ),
      ],
    );
  }
}
