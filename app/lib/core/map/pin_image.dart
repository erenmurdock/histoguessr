import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_text_styles.dart';

/// Which marker to draw.
enum PinKind {
  /// The player's guess while playing: accent (yellow) teardrop with a thick
  /// navy outline (reads on the light map and on yellow roads) and a dark
  /// dot. Never red: [AppColors.marker] is only for the actual location.
  guess,

  /// The player's guess in the result view: white teardrop with a navy
  /// outline and dot, so it differs from the actual one.
  guessResult,

  /// The correct location (result view): red ([AppColors.marker]) teardrop
  /// with a dark ring instead of a dot (told apart by shape and colour).
  correct,
}

/// Colors and dot shape of a [PinKind].
class PinStyle {
  const PinStyle({
    required this.fill,
    required this.outline,
    required this.mark,
    required this.ring,
    this.outlineWidth = 2,
  });

  final Color fill;
  final Color outline;

  /// Colour of the dot / ring in the head.
  final Color mark;

  /// true = a ring, false = a filled dot.
  final bool ring;

  /// Width of [outline], logical px.
  final double outlineWidth;
}

PinStyle pinStyleFor(PinKind kind) => switch (kind) {
  PinKind.guess => const PinStyle(
    fill: AppColors.accent,
    outline: AppColors.onAccent,
    mark: AppColors.onAccent,
    ring: false,
    outlineWidth: 2.5,
  ),
  PinKind.guessResult => const PinStyle(
    fill: AppColors.surface,
    outline: AppColors.onAccent,
    mark: AppColors.onAccent,
    ring: false,
  ),
  PinKind.correct => const PinStyle(
    fill: AppColors.marker,
    outline: AppColors.onMarker,
    mark: AppColors.onMarker,
    ring: true,
  ),
};

/// Draws a map pin to PNG bytes at [pixelRatio] x 32x40 logical px. No binary
/// asset is needed. The tip is at the bottom centre, so use
/// `iconAnchor: 'bottom'`.
Future<Uint8List> buildPinPng({
  PinKind kind = PinKind.guess,
  double pixelRatio = 2,
}) async {
  const w = 32.0;
  const h = 40.0;
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)..scale(pixelRatio);

  const r = 13.0; // head radius
  const cx = w / 2;
  const cy = r + 2;
  final path = ui.Path()
    ..moveTo(cx, h - 1)
    ..cubicTo(cx - 4, h - 10, cx - r, cy + 8, cx - r, cy)
    ..arcToPoint(
      const ui.Offset(cx + r, cy),
      radius: const ui.Radius.circular(r),
    )
    ..cubicTo(cx + r, cy + 8, cx + 4, h - 10, cx, h - 1)
    ..close();

  final style = pinStyleFor(kind);
  canvas.drawPath(
    path,
    ui.Paint()
      ..color = style.fill
      ..style = ui.PaintingStyle.fill
      ..isAntiAlias = true,
  );
  canvas.drawPath(
    path,
    ui.Paint()
      ..color = style.outline
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = style.outlineWidth
      ..isAntiAlias = true,
  );
  if (!style.ring) {
    canvas.drawCircle(
      const ui.Offset(cx, cy),
      5,
      ui.Paint()
        ..color = style.mark
        ..isAntiAlias = true,
    );
  } else {
    canvas.drawCircle(
      const ui.Offset(cx, cy),
      6,
      ui.Paint()
        ..color = style.mark
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..isAntiAlias = true,
    );
  }

  final image = await recorder.endRecording().toImage(
    (w * pixelRatio).round(),
    (h * pixelRatio).round(),
  );
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

/// Draws a small caption pill (fill, border, bold 10 px text) to
/// PNG bytes, for map symbols (A5.4: distance label, pin captions). Returns
/// the bytes and the logical size. Use with `iconAnchor: 'center'` or
/// 'bottom'.
Future<({Uint8List bytes, ui.Size size})> buildPillPng(
  String text, {
  Color textColor = AppColors.textPrimary,
  Color borderColor = AppColors.borderStrong,
  Color fillColor = AppColors.surface,
  double pixelRatio = 2,
  double fontSize = 13,
  double borderWidth = 1,
}) async {
  const padX = 8.0;
  const padY = 4.0;
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: AppTextStyles.tiny.copyWith(
        fontSize: fontSize,
        fontWeight: FontWeight.w700,
        color: textColor,
      ),
    ),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();

  final w = painter.width + 2 * padX + 2;
  final h = painter.height + 2 * padY + 2;
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)..scale(pixelRatio);
  final rect = ui.RRect.fromRectAndRadius(
    ui.Rect.fromLTWH(1, 1, w - 2, h - 2),
    const ui.Radius.circular(AppRadius.small),
  );
  canvas.drawRRect(
    rect,
    ui.Paint()
      ..color = fillColor
      ..isAntiAlias = true,
  );
  canvas.drawRRect(
    rect,
    ui.Paint()
      ..color = borderColor
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = borderWidth
      ..isAntiAlias = true,
  );
  painter.paint(canvas, ui.Offset(padX + 1, padY + 1));

  final image = await recorder.endRecording().toImage(
    (w * pixelRatio).ceil(),
    (h * pixelRatio).ceil(),
  );
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return (bytes: data!.buffer.asUint8List(), size: ui.Size(w, h));
}
