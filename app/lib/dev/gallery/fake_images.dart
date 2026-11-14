// Deterministic fake images for the gallery and golden tests (no network).
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// Always fails to load, so PhotoFrame shows its error state.
class FailingImage extends ImageProvider<FailingImage> {
  const FailingImage();

  @override
  Future<FailingImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    FailingImage key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(
    Future<ImageInfo>.error(Exception('FailingImage')),
  );
}

/// Never finishes loading, so PhotoFrame stays in its loading state.
class NeverLoadingImage extends ImageProvider<NeverLoadingImage> {
  const NeverLoadingImage();

  @override
  Future<NeverLoadingImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    NeverLoadingImage key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(Completer<ImageInfo>().future);
}
