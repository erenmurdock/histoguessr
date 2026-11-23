import 'dart:typed_data';

import 'image_processor.dart';

/// Outside the browser there is no canvas to re-encode with.
ImageProcessor createPlatformImageProcessor() => const _UnsupportedProcessor();

class _UnsupportedProcessor implements ImageProcessor {
  const _UnsupportedProcessor();

  @override
  Future<ProcessedImage> process(Uint8List source) => Future.error(
    const ImageProcessException(ImageProcessFailure.unsupported),
  );
}
