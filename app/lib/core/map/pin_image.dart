import 'dart:typed_data';
import 'dart:ui' as ui;

import '../theme/app_colors.dart';

/// Which marker to draw.
enum PinKind {
  /// The player's guess: accent teardrop with a dark dot.
  guess,

  /// The correct location (result view): success-colored teardrop with a
  /// ring instead of a dot, so the two are told apart by shape and color.
  correct,
}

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

  final fill = kind == PinKind.guess ? AppColors.accent : AppColors.success;
  canvas.drawPath(
    path,
    ui.Paint()
      ..color = fill
      ..style = ui.PaintingStyle.fill
      ..isAntiAlias = true,
  );
  canvas.drawPath(
    path,
    ui.Paint()
      ..color = AppColors.onAccent
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..isAntiAlias = true,
  );
  if (kind == PinKind.guess) {
    canvas.drawCircle(
      const ui.Offset(cx, cy),
      5,
      ui.Paint()
        ..color = AppColors.onAccent
        ..isAntiAlias = true,
    );
  } else {
    canvas.drawCircle(
      const ui.Offset(cx, cy),
      6,
      ui.Paint()
        ..color = AppColors.onAccent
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
