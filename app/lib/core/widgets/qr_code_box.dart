import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';

/// A scannable QR code (A8.1b): always BLACK modules on a WHITE field, never
/// theme colors (scanners need the contrast), with a quiet zone of at least
/// [AppSizes.qrQuietZoneModules] white modules on every side, drawn at least
/// [AppSizes.qrSize] px wide. On the dark card it is a white box.
///
/// The module size is a whole number of pixels so the code stays crisp; the
/// box is exactly `moduleSize * (modules + 2 * quietZone)` px square.
class QrCodeBox extends StatelessWidget {
  const QrCodeBox({
    super.key,
    required this.data,
    required this.semanticLabel,
    this.minSize = AppSizes.qrSize,
    this.maxSize,
  });

  /// At least this wide ...
  final double minSize;

  /// ... or, when set, at most this wide (a small code next to other things:
  /// the caller offers a large one, A13.5).
  final double? maxSize;

  /// The payload (for TOTP: the `otpauth://` URI). Never logged.
  final String data;
  final String semanticLabel;

  /// Pixel size of one module for a code of [modules] modules per side so the
  /// whole box (modules + quiet zone) is at least [minSize] px.
  static int moduleSizeFor(
    int modules, {
    double minSize = AppSizes.qrSize,
    int quietZone = AppSizes.qrQuietZoneModules,
  }) => math.max(1, (minSize / (modules + 2 * quietZone)).ceil());

  @override
  Widget build(BuildContext context) {
    final qr = QrCode.fromData(
      data: data,
      errorCorrectLevel: QrErrorCorrectLevel.M,
    );
    final all = qr.moduleCount + 2 * AppSizes.qrQuietZoneModules;
    final max = maxSize;
    final module = max == null
        ? moduleSizeFor(qr.moduleCount, minSize: minSize)
        : math.max(1, max ~/ all);
    final quiet = (module * AppSizes.qrQuietZoneModules).toDouble();
    final side = module * all;
    return Semantics(
      image: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.small),
        child: SizedBox(
          width: side.toDouble(),
          height: side.toDouble(),
          child: QrImageView.withQr(
            qr: qr,
            size: side.toDouble(),
            padding: EdgeInsets.all(quiet),
            backgroundColor: AppColors.qrBackground,
            eyeStyle: const QrEyeStyle(
              eyeShape: QrEyeShape.square,
              color: AppColors.qrForeground,
            ),
            dataModuleStyle: const QrDataModuleStyle(
              dataModuleShape: QrDataModuleShape.square,
              color: AppColors.qrForeground,
            ),
          ),
        ),
      ),
    );
  }
}
