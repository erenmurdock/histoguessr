// Developer-only gallery helpers. Exempt from the l10n rule (lib/dev).
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';

/// A titled gallery section. The [title] row is what the section menu scrolls to.
class GallerySection extends StatelessWidget {
  const GallerySection({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s56),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            key: ValueKey('section-title-$title'),
            style: AppTextStyles.headline3,
          ),
          const SizedBox(height: AppSpacing.s8),
          const Divider(height: 1, color: AppColors.border),
          const SizedBox(height: AppSpacing.s24),
          child,
        ],
      ),
    );
  }
}

/// A small captioned group inside a section.
class GalleryGroup extends StatelessWidget {
  const GalleryGroup({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: AppTextStyles.overline.copyWith(color: AppColors.textMuted),
          ),
          const SizedBox(height: AppSpacing.s12),
          child,
        ],
      ),
    );
  }
}

/// A row that wraps to the next line instead of overflowing.
Widget galleryWrap(List<Widget> children) => Wrap(
  spacing: AppSpacing.s16,
  runSpacing: AppSpacing.s16,
  crossAxisAlignment: WrapCrossAlignment.center,
  children: children,
);
