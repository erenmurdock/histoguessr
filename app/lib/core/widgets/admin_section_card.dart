import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';

/// A form section of the admin image page (A8.3c): surface card, radius 14,
/// padding 20, Barlow Condensed title with an optional muted description on its right,
/// then an optional [note] (info line) and the [child].
class AdminSectionCard extends StatelessWidget {
  const AdminSectionCard({
    super.key,
    required this.title,
    required this.child,
    this.description,
    this.note,
  });

  final String title;
  final String? description;

  /// Information line between the title and the fields.
  final String? note;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.s20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          width: AppSizes.borderWidth,
          color: AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: AppSpacing.s12,
            runSpacing: AppSpacing.s4,
            children: [
              Semantics(
                header: true,
                child: Text(title, style: AppTextStyles.adminSectionTitle),
              ),
              if (description != null)
                Text(
                  description!,
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.textMuted,
                  ),
                ),
            ],
          ),
          if (note != null) ...[
            const SizedBox(height: AppSpacing.s14),
            _InfoNote(text: note!),
          ],
          const SizedBox(height: AppSpacing.s14),
          child,
        ],
      ),
    );
  }
}

class _InfoNote extends StatelessWidget {
  const _InfoNote({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.s14,
      vertical: AppSpacing.s12,
    ),
    decoration: BoxDecoration(
      color: AppColors.background,
      borderRadius: BorderRadius.circular(AppRadius.card),
      border: Border.all(width: AppSizes.borderWidth, color: AppColors.border),
    ),
    child: Text(
      text,
      style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary),
    ),
  );
}
