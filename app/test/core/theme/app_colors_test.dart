import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_colors.dart';

void main() {
  group('AppColors hex values', () {
    final expected = <String, (Color, int)>{
      'background': (AppColors.background, 0xFFE6EBF4),
      'surface': (AppColors.surface, 0xFFFFFFFF),
      'surfaceRaised': (AppColors.surfaceRaised, 0xFFF3F6FB),
      'border': (AppColors.border, 0xFFD3DAE8),
      'borderStrong': (AppColors.borderStrong, 0xFF717FA1),
      'accent': (AppColors.accent, 0xFFF6C445),
      'onAccent': (AppColors.onAccent, 0xFF111D3F),
      'accentText': (AppColors.accentText, 0xFF172A5C),
      'textPrimary': (AppColors.textPrimary, 0xFF111D3F),
      'textSecondary': (AppColors.textSecondary, 0xFF475480),
      'textMuted': (AppColors.textMuted, 0xFF586385),
      'danger': (AppColors.danger, 0xFFA8321B),
      'success': (AppColors.success, 0xFF1B7246),
      'dock': (AppColors.dock, 0xFF172A5C),
      'dockRaised': (AppColors.dockRaised, 0xFF2A407C),
      'onDock': (AppColors.onDock, 0xFFFFFFFF),
      'track': (AppColors.track, 0xFF637BB8),
      'film': (AppColors.film, 0xFF0C1530),
      'flap': (AppColors.flap, 0xFFFFFFFF),
      'flapText': (AppColors.flapText, 0xFF111D3F),
      'flapSplit': (AppColors.flapSplit, 0xFFCDD4E3),
      'roundDone': (AppColors.roundDone, 0xFFA9C3E6),
      'marker': (AppColors.marker, 0xFFE4573D),
      'onMarker': (AppColors.onMarker, 0xFF111D3F),
      'scoreCardBackground': (AppColors.scoreCardBackground, 0xFF111D3F),
      'mapSea': (AppColors.mapSea, 0xFF9CC4FF),
      'mapLand': (AppColors.mapLand, 0xFFFFFFFF),
      'mapLandStroke': (AppColors.mapLandStroke, 0xFF1C3FA8),
      'scoreHigh': (AppColors.scoreHigh, 0xFFF6C445),
      'scoreMid': (AppColors.scoreMid, 0xFFA9C3E6),
      'scoreLow': (AppColors.scoreLow, 0xFF5A72B0),
      'scoreNone': (AppColors.scoreNone, 0xFF34416B),
      'qrBackground': (AppColors.qrBackground, 0xFFFFFFFF),
      'qrForeground': (AppColors.qrForeground, 0xFF000000),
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
