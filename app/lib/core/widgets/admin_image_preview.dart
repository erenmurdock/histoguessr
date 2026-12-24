import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'dashed_border.dart';
import 'interactive_surface.dart';

/// Image column top of the admin image page (A8.3c): a 3:2 preview (radius 14,
/// 1 px border, cover) and the dashed "Change image" / "Choose image" button
/// under it. With no [image] the 3:2 box is an empty dashed area.
class AdminImagePreview extends StatelessWidget {
  const AdminImagePreview({
    super.key,
    required this.image,
    required this.previewLabel,
    required this.emptyLabel,
    required this.buttonLabel,
    required this.onPick,
    this.busy = false,
    this.busyLabel,
  });

  /// null = no file chosen yet.
  final ImageProvider? image;
  final String previewLabel;
  final String emptyLabel;
  final String buttonLabel;

  /// null = the button is disabled.
  final VoidCallback? onPick;

  /// The file is being prepared / uploaded.
  final bool busy;
  final String? busyLabel;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.card);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: 3 / 2,
          child: image == null
              ? DashedBorder(
                  color: AppColors.borderStrong,
                  radius: AppRadius.card,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.s16),
                      child: Text(
                        emptyLabel,
                        textAlign: TextAlign.center,
                        style: AppTextStyles.bodySmall.copyWith(
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
                  ),
                )
              : Semantics(
                  image: true,
                  label: previewLabel,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: radius,
                      border: Border.all(
                        width: AppSizes.borderWidth,
                        color: AppColors.border,
                      ),
                      color: AppColors.surface,
                    ),
                    child: ClipRRect(
                      borderRadius: radius,
                      child: Image(
                        image: image!,
                        fit: BoxFit.cover,
                        excludeFromSemantics: true,
                        errorBuilder: (_, _, _) =>
                            const ColoredBox(color: AppColors.surface),
                      ),
                    ),
                  ),
                ),
        ),
        const SizedBox(height: AppSpacing.s14),
        InteractiveSurface(
          semanticLabel: buttonLabel,
          onTap: busy ? null : onPick,
          radius: AppRadius.button,
          builder: (context, hovered) => DashedBorder(
            color: hovered ? AppColors.accentText : AppColors.borderStrong,
            radius: AppRadius.button,
            child: SizedBox(
              height: AppSizes.buttonHeight48,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (busy)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.accentText,
                      ),
                    )
                  else
                    const Icon(
                      LucideIcons.upload,
                      size: 16,
                      color: AppColors.textPrimary,
                    ),
                  const SizedBox(width: AppSpacing.s8),
                  Flexible(
                    child: Text(
                      busy ? (busyLabel ?? buttonLabel) : buttonLabel,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.label.copyWith(
                        fontSize: 15,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
