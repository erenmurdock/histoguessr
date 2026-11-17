import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_opacity.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';

/// The day's five rounds as decorative placeholders (A6.2).
///
/// NEVER shows a real image: before the game starts no photo may leave the
/// server (approved deviation from the design). Each slot is a sepia/grey
/// gradient with the round number; finished rounds carry a check mark.
class DailySlotRow extends StatelessWidget {
  const DailySlotRow({
    super.key,
    required this.count,
    required this.done,
    required this.slotLabel,
    required this.doneLabel,
  });

  /// Below this width the row wraps 3 + 2.
  static const double wrapBelow = 480;
  static const double gap = 12;

  final int count;

  /// Rounds already played (slots 1..done get a check).
  final int done;
  final String Function(int number) slotLabel;
  final String Function(int number) doneLabel;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final perRow = c.maxWidth < wrapBelow ? 3 : count;
        final w = (c.maxWidth - gap * (perRow - 1)) / perRow;
        return Wrap(
          alignment: WrapAlignment.center,
          spacing: gap,
          runSpacing: gap,
          children: [
            for (var i = 1; i <= count; i++)
              SizedBox(
                width: w,
                child: AspectRatio(
                  aspectRatio: 3 / 4,
                  child: _Slot(
                    number: i,
                    done: i <= done,
                    label: i <= done ? doneLabel(i) : slotLabel(i),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Slot extends StatelessWidget {
  const _Slot({required this.number, required this.done, required this.label});

  final int number;
  final bool done;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.r12),
          border: Border.all(
            width: AppSizes.borderWidth,
            color: done ? AppColors.accent : AppColors.border,
          ),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppColors.mapLand,
              AppColors.inactive,
              AppColors.surfaceRaised,
            ],
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.r12),
          child: Stack(
            fit: StackFit.expand,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(-0.4, -0.5),
                    radius: 0.9,
                    colors: [
                      AppColors.mapLandStroke.withValues(
                        alpha: AppOpacity.dailySlotGlow,
                      ),
                      AppColors.mapLandStroke.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
              Center(
                child: Text(
                  '$number',
                  style: AppTextStyles.title1.copyWith(
                    fontSize: 32,
                    shadows: [
                      Shadow(
                        color: AppColors.shadow.withValues(
                          alpha: AppOpacity.panelShadow,
                        ),
                        blurRadius: AppSpacing.s8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
              if (done)
                Positioned(
                  top: AppSpacing.s8,
                  right: AppSpacing.s8,
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: const BoxDecoration(
                      color: AppColors.accent,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      LucideIcons.check,
                      size: AppSizes.icon14,
                      color: AppColors.onAccent,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
