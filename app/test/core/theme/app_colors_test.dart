import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_colors.dart';

void main() {
  group('AppColors hex values', () {
    final expected = <String, (Color, int)>{
      'background': (AppColors.background, 0xFF15120E),
      'surface': (AppColors.surface, 0xFF1F1A14),
      'surfaceRaised': (AppColors.surfaceRaised, 0xFF2A2116),
      'border': (AppColors.border, 0xFF3A3127),
      'borderStrong': (AppColors.borderStrong, 0xFF5A4527),
      'accent': (AppColors.accent, 0xFFE3A945),
      'accentLight': (AppColors.accentLight, 0xFFF0C072),
      'onAccent': (AppColors.onAccent, 0xFF1A140C),
      'textPrimary': (AppColors.textPrimary, 0xFFEFE7D6),
      'textSecondary': (AppColors.textSecondary, 0xFFCFC4AE),
      'textMuted': (AppColors.textMuted, 0xFFB5A88F),
      'danger': (AppColors.danger, 0xFFEE8F7E),
      'success': (AppColors.success, 0xFF8FCB8B),
      'mapSea': (AppColors.mapSea, 0xFF1E2A2A),
      'mapLand': (AppColors.mapLand, 0xFF5C4D38),
      'mapLandStroke': (AppColors.mapLandStroke, 0xFF7A6648),
      'inactive': (AppColors.inactive, 0xFF4A3F32),
      'scoreHigh': (AppColors.scoreHigh, 0xFFE3A945),
      'scoreMid': (AppColors.scoreMid, 0xFFA57E3C),
      'scoreLow': (AppColors.scoreLow, 0xFF6A5132),
      'scoreNone': (AppColors.scoreNone, 0xFF3A3127),
    };
    expected.forEach((name, v) {
      test(name, () => expect(v.$1.toARGB32(), v.$2));
    });
  });

  group('scoreLevelColor', () {
    final cases = <int, Color>{
      0: AppColors.scoreNone,
      999: AppColors.scoreNone,
      1000: AppColors.scoreLow,
      2499: AppColors.scoreLow,
      2500: AppColors.scoreMid,
      3999: AppColors.scoreMid,
      4000: AppColors.scoreHigh,
      5000: AppColors.scoreHigh,
    };
    cases.forEach((score, color) {
      test('$score', () => expect(AppColors.scoreLevelColor(score), color));
    });
  });
}
