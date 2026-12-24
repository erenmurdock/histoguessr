import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';

/// One line of [AdminFileChecksCard]: [ok] shows the accent check, otherwise
/// a muted cross.
class AdminFileCheck {
  const AdminFileCheck({required this.text, required this.ok});

  final String text;
  final bool ok;
}

/// "File checks" card of the admin image page (A8.3c): surface, radius 14,
/// padding 16, 15/700 title and 14 px lines with a 16 px state icon. The state
/// is also in the text for screen readers.
class AdminFileChecksCard extends StatelessWidget {
  const AdminFileChecksCard({
    super.key,
    required this.title,
    required this.checks,
    required this.okLabel,
    required this.notOkLabel,
    this.emptyText,
    this.note,
  });

  final String title;
  final List<AdminFileCheck> checks;

  /// Read out before a passing / failing line.
  final String okLabel;
  final String notOkLabel;

  /// Shown instead of the list when there is no file yet.
  final String? emptyText;

  /// A muted line under the list (e.g. "based on the saved version").
  final String? note;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.s16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          width: AppSizes.borderWidth,
          color: AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: AppTextStyles.body.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.s10),
          if (checks.isEmpty && emptyText != null)
            Text(
              emptyText!,
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textMuted,
              ),
            )
          else
            for (var i = 0; i < checks.length; i++) ...[
              if (i > 0) const SizedBox(height: AppSpacing.s8),
              Semantics(
                container: true,
                label:
                    '${checks[i].ok ? okLabel : notOkLabel}: '
                    '${checks[i].text}',
                excludeSemantics: true,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(
                        checks[i].ok ? LucideIcons.check : LucideIcons.x,
                        size: 16,
                        color: checks[i].ok
                            ? AppColors.accentText
                            : AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.s8),
                    Expanded(
                      child: Text(
                        checks[i].text,
                        style: AppTextStyles.bodySmall.copyWith(
                          color: checks[i].ok
                              ? AppColors.textPrimary
                              : AppColors.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          if (note != null) ...[
            const SizedBox(height: AppSpacing.s10),
            Text(
              note!,
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textMuted,
                fontSize: 13,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
