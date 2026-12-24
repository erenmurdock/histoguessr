import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_colors.dart';

/// WCAG 2.x relative luminance.
double _luminance(Color c) {
  double ch(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

double contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  test('formula sanity: black on white is 21, same colour is 1', () {
    expect(
      contrast(const Color(0xFF000000), const Color(0xFFFFFFFF)),
      closeTo(21, 0.01),
    );
    expect(contrast(AppColors.accent, AppColors.accent), closeTo(1, 1e-9));
  });

  const lightGrounds = <String, Color>{
    'background': AppColors.background,
    'surface': AppColors.surface,
    'surfaceRaised': AppColors.surfaceRaised,
  };

  group('text on light grounds >= 4.5', () {
    const texts = <String, Color>{
      'textPrimary': AppColors.textPrimary,
      'textSecondary': AppColors.textSecondary,
      'textMuted': AppColors.textMuted,
      'accentText': AppColors.accentText,
      'danger': AppColors.danger,
      'success': AppColors.success,
    };
    for (final t in texts.entries) {
      for (final g in lightGrounds.entries) {
        test('${t.key} on ${g.key}', () {
          expect(contrast(t.value, g.value), greaterThanOrEqualTo(4.5));
        });
      }
    }
  });

  group('text on fills >= 4.5', () {
    final pairs = <String, (Color, Color)>{
      'onAccent on accent': (AppColors.onAccent, AppColors.accent),
      'onAccent on accentLight (hover)': (
        AppColors.onAccent,
        AppColors.accentLight,
      ),
      'onDock on dock': (AppColors.onDock, AppColors.dock),
      'onDock on dockRaised': (AppColors.onDock, AppColors.dockRaised),
      'onDock on film': (AppColors.onDock, AppColors.film),
      'onDock on scoreCardBackground': (
        AppColors.onDock,
        AppColors.scoreCardBackground,
      ),
      'onDockMuted on dock': (AppColors.onDockMuted, AppColors.dock),
      'onDockMuted on film': (AppColors.onDockMuted, AppColors.film),
      'onDockMuted on scoreCardBackground': (
        AppColors.onDockMuted,
        AppColors.scoreCardBackground,
      ),
      'accent on dock': (AppColors.accent, AppColors.dock),
      'accent on film (answer caption eyebrow)': (
        AppColors.accent,
        AppColors.film,
      ),
      'accent on scoreCardBackground': (
        AppColors.accent,
        AppColors.scoreCardBackground,
      ),
      'flapText on flap': (AppColors.flapText, AppColors.flap),
      'onMarker on marker': (AppColors.onMarker, AppColors.marker),
      'onDock on accentText (badge)': (AppColors.onDock, AppColors.accentText),
      'textPrimary on roundDone': (AppColors.textPrimary, AppColors.roundDone),
    };
    pairs.forEach((name, p) {
      test(name, () {
        expect(contrast(p.$1, p.$2), greaterThanOrEqualTo(4.5));
      });
    });
  });

  group('icons, control edges and markers >= 3', () {
    final pairs = <String, (Color, Color)>{
      for (final g in lightGrounds.entries) ...{
        'borderStrong on ${g.key}': (AppColors.borderStrong, g.value),
        'accentText on ${g.key}': (AppColors.accentText, g.value),
        'marker on ${g.key}': (AppColors.marker, g.value),
      },
      'track on dock': (AppColors.track, AppColors.dock),
      'accent on dock': (AppColors.accent, AppColors.dock),
      'roundDone on scoreCardBackground': (
        AppColors.roundDone,
        AppColors.scoreCardBackground,
      ),
      'scoreHigh on scoreCardBackground': (
        AppColors.scoreHigh,
        AppColors.scoreCardBackground,
      ),
      'scoreMid on scoreCardBackground': (
        AppColors.scoreMid,
        AppColors.scoreCardBackground,
      ),
      'scoreLow on scoreCardBackground': (
        AppColors.scoreLow,
        AppColors.scoreCardBackground,
      ),
    };
    pairs.forEach((name, p) {
      test(name, () {
        expect(contrast(p.$1, p.$2), greaterThanOrEqualTo(3));
      });
    });
  });

  test('the yellow fill is NOT a text colour on light grounds', () {
    // Documents why accentText exists: accent on white is ~1.63.
    expect(contrast(AppColors.accent, AppColors.surface), lessThan(3));
  });

  test('QR code stays pure black on pure white', () {
    expect(AppColors.qrBackground.toARGB32(), 0xFFFFFFFF);
    expect(AppColors.qrForeground.toARGB32(), 0xFF000000);
  });
}
