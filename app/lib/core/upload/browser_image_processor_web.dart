import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'canvas_backdrop.dart';
import 'image_processor.dart';
import 'upload_rules.dart';

ImageProcessor createPlatformImageProcessor() => const BrowserImageProcessor();

/// Re-encodes an image in the browser (A8.3b, option C):
/// `createImageBitmap` (EXIF orientation applied, colours converted to the
/// canvas' sRGB) -> step-wise halving + one high-quality final draw on an
/// opaque OffscreenCanvas -> `convertToBlob('image/webp')`. Re-encoding drops
/// every metadata block (EXIF, GPS, ICC, XMP). No upscaling.
///
/// Safari returns PNG when asked for WebP: the blob type is checked and
/// [ImageProcessFailure.webpUnsupported] is thrown.
class BrowserImageProcessor implements ImageProcessor {
  const BrowserImageProcessor();

  @override
  Future<ProcessedImage> process(Uint8List source) async {
    if (source.length > UploadRules.maxSourceBytes) {
      throw const ImageProcessException(ImageProcessFailure.inputTooLarge);
    }
    if (!globalContext.has('OffscreenCanvas') ||
        !globalContext.has('createImageBitmap')) {
      throw const ImageProcessException(ImageProcessFailure.webpUnsupported);
    }

    final web.ImageBitmap bitmap;
    try {
      bitmap = await web.window
          .createImageBitmap(
            web.Blob([source.toJS].toJS),
            web.ImageBitmapOptions(
              imageOrientation: 'from-image',
              colorSpaceConversion: 'default',
            ),
          )
          .toDart;
    } catch (_) {
      throw const ImageProcessException(ImageProcessFailure.decodeFailed);
    }

    try {
      final w = bitmap.width;
      final h = bitmap.height;
      if (w < 1 || h < 1) {
        throw const ImageProcessException(ImageProcessFailure.decodeFailed);
      }
      if (w * h > UploadRules.maxSourcePixels) {
        throw const ImageProcessException(ImageProcessFailure.inputTooLarge);
      }
      if (math.max(w, h) < UploadRules.fullMinLongSide) {
        throw const ImageProcessException(ImageProcessFailure.tooSmall);
      }

      final (fw, fh) = fitWithin(w, h, UploadRules.fullMaxSide);
      final fullCanvas = _scaled(bitmap, w, h, fw, fh);
      final full = await _encode(fullCanvas, UploadRules.fullQuality);

      final (tw, th) = fitWithin(fw, fh, UploadRules.thumbMaxSide);
      final thumbCanvas = _scaled(fullCanvas, fw, fh, tw, th);
      final thumb = await _encode(thumbCanvas, UploadRules.thumbQuality);

      return ProcessedImage(full: full, thumb: thumb, width: fw, height: fh);
    } on ImageProcessException {
      rethrow;
    } catch (_) {
      // Canvas / encoder failures (out of memory, missing API).
      throw const ImageProcessException(ImageProcessFailure.webpUnsupported);
    } finally {
      bitmap.close();
    }
  }

  /// Halves while the result stays at least the target size (sharper than
  /// one big drawImage step), then draws the exact target size.
  web.OffscreenCanvas _scaled(JSObject src, int sw, int sh, int tw, int th) {
    var current = src;
    var cw = sw;
    var ch = sh;
    while (cw ~/ 2 >= tw && ch ~/ 2 >= th) {
      cw ~/= 2;
      ch ~/= 2;
      current = _draw(current, cw, ch);
    }
    return _draw(current, tw, th);
  }

  web.OffscreenCanvas _draw(JSObject src, int w, int h) {
    final canvas = web.OffscreenCanvas(w, h);
    // Opaque: the encoder writes a plain VP8 file (no alpha chunk).
    final ctx = canvas.getContext(
      '2d',
      {'alpha': false}.jsify(),
    ) as web.OffscreenCanvasRenderingContext2D;
    ctx
      ..imageSmoothingEnabled = true
      ..imageSmoothingQuality = 'high';
    // Transparent PNG pixels are flattened onto white (A8.3c).
    drawOnWhite(
      setFillColor: (c) => ctx.fillStyle = c.toJS,
      fillRect: (x, y, fw, fh) => ctx.fillRect(x, y, fw, fh),
      draw: () => ctx.drawImage(src, 0, 0, w, h),
      width: w,
      height: h,
    );
    return canvas;
  }

  Future<Uint8List> _encode(web.OffscreenCanvas canvas, double quality) async {
    final blob = await canvas
        .convertToBlob(
          web.ImageEncodeOptions(type: 'image/webp', quality: quality),
        )
        .toDart;
    if (blob.type != 'image/webp') {
      throw const ImageProcessException(ImageProcessFailure.webpUnsupported);
    }
    final buffer = await blob.arrayBuffer().toDart;
    return buffer.toDart.asUint8List();
  }
}
