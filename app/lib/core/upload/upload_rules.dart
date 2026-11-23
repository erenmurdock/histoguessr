import 'dart:math' as math;

/// Size rules of one image upload (A8.3b). Same values and the same integer
/// rounding as the upload Edge Function (`supabase/functions/_shared/webp.ts`)
/// and `admin_complete_upload`; tested against the shared vectors.
abstract final class UploadRules {
  static const maxFullBytes = 3 * 1024 * 1024;
  static const maxThumbBytes = 400 * 1024;
  static const fullMaxSide = 1600;
  static const fullMinLongSide = 1000;
  static const thumbMaxSide = 480;

  /// Largest source file the browser is asked to decode (protects memory).
  static const maxSourceBytes = 50 * 1024 * 1024;

  /// Largest decoded source (pixels) the browser is asked to scale.
  static const maxSourcePixels = 100 * 1000 * 1000;

  /// WebP quality of the full image / the thumbnail (A8.3b decision D3).
  static const fullQuality = 0.86;
  static const thumbQuality = 0.80;
}

/// Size of an image whose long side is at most [maxSide]; never upscales.
/// round(side * maxSide / long) with integers only (same in TypeScript).
(int, int) fitWithin(int width, int height, int maxSide) {
  final long = math.max(width, height);
  if (long <= maxSide) return (width, height);
  int scale(int side) => math.max(1, (side * maxSide * 2 + long) ~/ (2 * long));
  return (scale(width), scale(height));
}

/// Rules for one upload (byte limits, full long side 1000-1600, thumbnail =
/// full scaled to 480 px +-1). Null = fine, otherwise the server's code.
String? uploadPairProblem({
  required (int, int) full,
  required (int, int) thumb,
  required int bytesFull,
  required int bytesThumb,
}) {
  if (bytesFull < 1 || bytesThumb < 1) return 'invalid_webp';
  if (bytesFull > UploadRules.maxFullBytes ||
      bytesThumb > UploadRules.maxThumbBytes) {
    return 'file_too_large';
  }
  final (w, h) = full;
  final long = math.max(w, h);
  if (w < 1 ||
      h < 1 ||
      w > UploadRules.fullMaxSide ||
      h > UploadRules.fullMaxSide ||
      long < UploadRules.fullMinLongSide) {
    return 'invalid_dimensions';
  }
  final (tw, th) = fitWithin(w, h, UploadRules.thumbMaxSide);
  if ((thumb.$1 - tw).abs() > 1 || (thumb.$2 - th).abs() > 1) {
    return 'thumb_mismatch';
  }
  return null;
}
