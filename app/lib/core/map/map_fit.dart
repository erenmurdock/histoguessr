import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';

/// Pin and caption geometry of the result map (the real map draws the
/// captions above the pins: pin [pinHeight], gap [captionGap]).
const double resultPinHeight = 40;
const double resultCaptionGap = 6;

/// Width and height of a caption pill for [text] (same style and padding as
/// `buildPillPng`).
Size captionPillSize(String text, {double fontSize = 13}) {
  final p = TextPainter(
    text: TextSpan(
      text: text,
      style: AppTextStyles.tiny.copyWith(
        fontSize: fontSize,
        fontWeight: FontWeight.w700,
      ),
    ),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();
  return Size(p.width + 2 * 8 + 2, p.height + 2 * 4 + 2);
}

/// Camera padding of the result map (A12.2): the fitted points keep room
/// for their captions (half the widest caption on the sides, pin + caption
/// above) and the captions stay clear of the zoom buttons on the right
/// ([controlsWidth]) and of the attribution at the bottom
/// ([attributionHeight]).
EdgeInsets resultFitPadding({
  required Iterable<String> captions,
  required double controlsWidth,
  required double attributionHeight,
  double margin = AppSpacing.s12,
}) {
  var widest = 0.0;
  var tallest = 0.0;
  for (final c in captions) {
    if (c.isEmpty) continue;
    final s = captionPillSize(c);
    widest = math.max(widest, s.width);
    tallest = math.max(tallest, s.height);
  }
  final half = widest / 2;
  return EdgeInsets.fromLTRB(
    half + margin,
    resultPinHeight + resultCaptionGap + tallest + margin,
    math.max(half, controlsWidth) + margin,
    attributionHeight + margin,
  );
}
