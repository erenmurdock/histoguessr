import 'dart:typed_data';

import 'image_processor.dart';
import 'image_upload_api.dart';
import 'upload_error.dart';
import 'upload_rules.dart';
import 'webp_diagnostics.dart';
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

      final fullBytes = stripIccProfile(image.full);
      final thumbBytes = stripIccProfile(image.thumb);
      final full = _inspect(fullBytes);
      final thumb = _inspect(thumbBytes);
      final problem = uploadPairProblem(
        full: (full.width, full.height),
        thumb: (thumb.width, thumb.height),
        bytesFull: fullBytes.length,
        bytesThumb: thumbBytes.length,
      );
      if (problem != null) throw ImageUploadError(problem);

      final uploaded = await _api.upload(full: fullBytes, thumb: thumbBytes);
      return uploaded.withBytes(
        full: fullBytes.length,
        thumb: thumbBytes.length,
      );
    } finally {
      _busy = false;
    }
  }

  /// Developer diagnostics (DEV_PAGE=upload): prepares [source] exactly like
  /// [upload] but sends nothing, and describes the structure of the browser's
  /// output before and after the ICC strip (chunks, flags, sizes, verdicts).
  /// Structure only, never file content.
  Future<String> diagnose(Uint8List source) async {
    final ProcessedImage image;
    try {
      image = await _processor.process(source);
    } on ImageProcessException catch (e) {
      return 'işlemci hatası: ${e.failure.code}';
    } catch (e) {
      return 'işlemci hatası: ${e.runtimeType}';
    }
    final buf = StringBuffer();
    for (final (label, raw) in [('full', image.full), ('thumb', image.thumb)]) {
      buf.writeln('[$label] tarayıcı çıktısı: ${describeWebp(raw)}');
      final cleaned = stripIccProfile(raw);
      if (cleaned.length != raw.length) {
        buf.writeln(
          '[$label] ICCP temizlendikten sonra: ${describeWebp(cleaned)}',
        );
      }
    }
    final full = inspectWebp(stripIccProfile(image.full));
    final thumb = inspectWebp(stripIccProfile(image.thumb));
    buf.write(
      '[çift] ${describePair(full: (full.width, full.height), thumb: (thumb.width, thumb.height), bytesFull: stripIccProfile(image.full).length, bytesThumb: stripIccProfile(image.thumb).length)}',
    );
    return buf.toString();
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
