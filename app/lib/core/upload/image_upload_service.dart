import 'dart:typed_data';

import 'image_processor.dart';
import 'image_upload_api.dart';
import 'upload_error.dart';
import 'upload_rules.dart';
import 'webp_inspector.dart';

/// Prepares and uploads one image (A8.3b): browser re-encode -> our own WebP
/// and size checks (the same rules the Edge Function applies, so a bad file
/// never leaves the browser) -> `admin-upload`. One upload at a time.
///
/// Throws [ImageUploadError] only.
class ImageUploadService {
  ImageUploadService({required this._processor, required this._api});

  final ImageProcessor _processor;
  final ImageUploadApi _api;
  bool _busy = false;

  bool get busy => _busy;

  Future<UploadedImage> upload(Uint8List source) async {
    if (_busy) throw const ImageUploadError('upload_in_progress');
    _busy = true;
    try {
      final ProcessedImage image;
      try {
        image = await _processor.process(source);
      } on ImageProcessException catch (e) {
        throw ImageUploadError(e.failure.code);
      } catch (_) {
        throw const ImageUploadError('decode_failed');
      }

      final full = _inspect(image.full);
      final thumb = _inspect(image.thumb);
      final problem = uploadPairProblem(
        full: (full.width, full.height),
        thumb: (thumb.width, thumb.height),
        bytesFull: image.full.length,
        bytesThumb: image.thumb.length,
      );
      if (problem != null) throw ImageUploadError(problem);

      return await _api.upload(full: image.full, thumb: image.thumb);
    } finally {
      _busy = false;
    }
  }

  /// Another format (Safari: PNG) -> `webp_unsupported`; a WebP the server
  /// would refuse -> `client_output_invalid`.
  WebpInspection _inspect(Uint8List bytes) {
    if (!looksLikeWebp(bytes)) {
      throw const ImageUploadError('webp_unsupported');
    }
    final result = inspectWebp(bytes);
    if (!result.isOk) throw const ImageUploadError('client_output_invalid');
    return result;
  }
}
