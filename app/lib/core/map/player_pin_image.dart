import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import '../profile/avatars.dart';
import '../theme/app_colors.dart';
import '../theme/app_room_theme.dart';
import 'player_pins.dart';

/// An avatar in its ring as a map image (A13.6), [pixelRatio] x
/// [PlayerPinStyle.head] logical px, or without [pointer] a plain disc.
/// A picture that cannot be read leaves the empty ring.
Future<Uint8List> buildPlayerPinPng({
  required int avatarId,
  required PlayerPinStyle style,
  required bool isMe,
  required bool faded,
  required bool pointer,
  double pixelRatio = 2,
}) async {
  ui.Image? avatar;
  try {
    final data = await rootBundle.load(
      avatarAsset(avatarId, AvatarVariant.chest256),
    );
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    avatar = (await codec.getNextFrame()).image;
  } on Object {
    avatar = null;
  }

  final d = style.diameter;
  final size = pointer ? style.head : ui.Size(d, d);
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)..scale(pixelRatio);
  final centre = ui.Offset(d / 2, d / 2);
  ui.Paint fill(ui.Color color) => ui.Paint()
    ..color = color
    ..isAntiAlias = true;

  if (pointer) {
    canvas.drawPath(
      ui.Path()
        ..moveTo(d / 2 - style.pointerWidth / 2, d - style.pointer / 2)
        ..lineTo(d / 2 + style.pointerWidth / 2, d - style.pointer / 2)
        ..lineTo(d / 2, size.height)
        ..close(),
      fill(AppColors.textPrimary),
    );
  }
  canvas
    ..drawCircle(centre, d / 2, fill(AppColors.textPrimary))
    ..drawCircle(
      centre,
      d / 2 - style.outline,
      fill(isMe ? AppColors.accent : AppColors.surface),
    );
  final inner = ui.Rect.fromCircle(center: centre, radius: style.avatar / 2);
  canvas
    ..drawOval(inner, fill(AppColors.roundDone))
    ..clipPath(ui.Path()..addOval(inner));
  if (avatar != null) {
    final side = avatar.width < avatar.height ? avatar.width : avatar.height;
    canvas.drawImageRect(
      avatar,
      ui.Rect.fromLTWH(
        (avatar.width - side) / 2,
        0,
        side.toDouble(),
        side.toDouble(),
      ),
      inner,
      ui.Paint()
        ..filterQuality = ui.FilterQuality.medium
        ..color = AppColors.surface.withValues(
          alpha: faded ? AppRoomSizes.offlineOpacity : 1,
        ),
    );
  }

  final image = await recorder.endRecording().toImage(
    (size.width * pixelRatio).round(),
    (size.height * pixelRatio).round(),
  );
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}
