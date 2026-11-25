import 'dart:typed_data';

import 'image_processor_stub.dart'
    if (dart.library.js_interop) 'browser_image_processor_web.dart'
    as platform;

/// Why the browser could not prepare an image (A8.3b). [code] is also the
/// [ImageUploadError] code the service reports.
enum ImageProcessFailure {
  /// The browser cannot encode WebP (Safari returns PNG) or lacks
  /// OffscreenCanvas.
  webpUnsupported('webp_unsupported'),

  /// Not an image the browser can decode.
  decodeFailed('decode_failed'),

  /// Long side under 1000 px (no upscaling).
  tooSmall('too_small'),

  /// Source file or decoded pixel count over the safety limits.
  inputTooLarge('input_too_large'),

  /// Not running in a browser.
  unsupported('unsupported');

  const ImageProcessFailure(this.code);

  final String code;
}

class ImageProcessException implements Exception {
  const ImageProcessException(this.failure);

  final ImageProcessFailure failure;

  @override
  String toString() => 'ImageProcessException(${failure.code})';
}

/// The two WebP files of one upload, re-encoded by the browser: orientation
/// applied, colours in sRGB, no metadata (A8.3b).
class ProcessedImage {
  const ProcessedImage({
    required this.full,
    required this.thumb,
    required this.width,
    required this.height,
  });

  final Uint8List full;
  final Uint8List thumb;

  /// Size of [full].
  final int width;
  final int height;
}

/// Turns a source file (JPEG, PNG, WebP, ... whatever the browser decodes)
/// into the full (long side <= 1600) and thumb (<= 480) WebP files.
/// Throws [ImageProcessException]. Tests use a fake.
abstract interface class ImageProcessor {
  Future<ProcessedImage> process(Uint8List source);
}

/// The browser implementation on web, an always-[unsupported] one elsewhere.
ImageProcessor createImageProcessor() =>
    platform.createPlatformImageProcessor();
