// Temporary developer page. Exempt from the l10n rule; not shown in production.
import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_radius.dart';
import '../core/theme/app_spacing.dart';
import '../core/theme/app_text_styles.dart';
import 'components_preview_section.dart';

class ThemePreviewPage extends StatelessWidget {
  const ThemePreviewPage({super.key});

  static const Map<String, Color> colors = {
    'background': AppColors.background,
    'surface': AppColors.surface,
    'surfaceRaised': AppColors.surfaceRaised,
    'border': AppColors.border,
    'borderStrong': AppColors.borderStrong,
    'accent': AppColors.accent,
    'accentLight': AppColors.accentLight,
    'onAccent': AppColors.onAccent,
    'textPrimary': AppColors.textPrimary,
    'textSecondary': AppColors.textSecondary,
    'textMuted': AppColors.textMuted,
    'danger': AppColors.danger,
    'success': AppColors.success,
    'mapSea': AppColors.mapSea,
    'mapLand': AppColors.mapLand,
    'mapLandStroke': AppColors.mapLandStroke,
    'inactive': AppColors.inactive,
    'scoreHigh': AppColors.scoreHigh,
    'scoreMid': AppColors.scoreMid,
    'scoreLow': AppColors.scoreLow,
    'scoreNone': AppColors.scoreNone,
  };

  static const Map<String, TextStyle> textStyles = {
    'display': AppTextStyles.display,
    'headline1': AppTextStyles.headline1,
    'headline2': AppTextStyles.headline2,
    'headline3': AppTextStyles.headline3,
    'title1': AppTextStyles.title1,
    'title2': AppTextStyles.title2,
    'title3': AppTextStyles.title3,
    'scoreHero': AppTextStyles.scoreHero,
    'bodyLarge': AppTextStyles.bodyLarge,
    'body': AppTextStyles.body,
    'bodySmall': AppTextStyles.bodySmall,
    'label': AppTextStyles.label,
    'labelSmall': AppTextStyles.labelSmall,
    'button': AppTextStyles.button,
    'caption': AppTextStyles.caption,
    'overline': AppTextStyles.overline,
    'tiny': AppTextStyles.tiny,
  };

  static String _hex(Color c) {
    final v = c.toARGB32() & 0xFFFFFF;
    return '#${v.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  Widget _section(String title) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.s32, bottom: AppSpacing.s16),
    child: Text(title, style: AppTextStyles.title1),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SelectionArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.s32),
          children: [
            const Text('Theme Preview', style: AppTextStyles.headline2),
            _section('Colors'),
            Wrap(
              spacing: AppSpacing.s16,
              runSpacing: AppSpacing.s16,
              children: [
                for (final e in colors.entries)
                  SizedBox(
                    width: 160,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          height: 56,
                          decoration: BoxDecoration(
                            color: e.value,
                            borderRadius: BorderRadius.circular(AppRadius.r8),
                            border: Border.all(color: AppColors.borderStrong),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.s8),
                        Text(e.key, style: AppTextStyles.labelSmall),
                        Text(
                          _hex(e.value),
                          style: AppTextStyles.caption.copyWith(
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            _section('Text styles'),
            for (final e in textStyles.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.s16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${e.key} · ${e.value.fontFamily} ${e.value.fontWeight?.value} ${e.value.fontSize}',
                      style: AppTextStyles.caption.copyWith(
                        color: AppColors.textMuted,
                      ),
                    ),
                    Text(
                      e.key == 'scoreHero'
                          ? '9,876 / 10,000'
                          : 'Roma Imparatorluğu 1453',
                      style: e.value,
                    ),
                  ],
                ),
              ),
            _section('Spacing'),
            for (final s in AppSpacing.all)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.s8),
                child: Row(
                  children: [
                    SizedBox(
                      width: 64,
                      child: Text('${s.toInt()}', style: AppTextStyles.label),
                    ),
                    Container(width: s, height: 16, color: AppColors.accent),
                  ],
                ),
              ),
            _section('Radius'),
            Wrap(
              spacing: AppSpacing.s16,
              runSpacing: AppSpacing.s16,
              children: [
                for (final r in AppRadius.all)
                  Column(
                    children: [
                      Container(
                        width: 80,
                        height: 56,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceRaised,
                          border: Border.all(color: AppColors.accent),
                          borderRadius: BorderRadius.circular(r),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.s4),
                      Text('${r.toInt()}', style: AppTextStyles.caption),
                    ],
                  ),
              ],
            ),
            _section('Bileşenler'),
            const ComponentsPreviewSection(),
          ],
        ),
      ),
    );
  }
}
