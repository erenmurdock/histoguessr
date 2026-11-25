/// Failure of an image upload (A8.3b). [code] is a constant: either the
/// upload Edge Function's `{"error": code}` or a client-side tag. Never
/// carries a raw message, token or file bytes.
class ImageUploadError implements Exception {
  const ImageUploadError(this.code);

  final String code;

  /// Codes the Edge Function may answer with (`admin-upload/handler.ts`).
  static const serverCodes = {
    'bad_request',
    'admin_required',
    'mfa_required',
    'origin_not_allowed',
    'method_not_allowed',
    'duplicate_image',
    'key_conflict',
    'upload_invalid',
    'length_required',
    'file_too_large',
    'payload_too_large',
    'invalid_dimensions',
    'invalid_upload',
    'invalid_webp',
    'thumb_mismatch',
    'webp_animated',
    'webp_metadata',
    'too_many_uploads',
    'server_error',
    'storage_failed',
  };

  /// Client-side codes: browser processing ([ImageProcessFailure] codes),
  /// transport and our own checks.
  static const clientCodes = {
    'webp_unsupported',
    'decode_failed',
    'too_small',
    'input_too_large',
    'unsupported',
    'upload_in_progress',
    'client_output_invalid',
    'network_error',
    'gateway_unauthorized',
    'function_missing',
    'parse_error',
    'unknown',
  };

  /// Maps a non-2xx answer of the function. Unknown bodies never leak: the
  /// gateway's own 401 ("Invalid JWT", see docs/ops/a8_3_upload_setup.md) and
  /// 404 (function not deployed) get their own codes, the rest `server_error`.
  factory ImageUploadError.fromResponse(int status, Object? details) {
    if (details is Map) {
      final error = details['error'];
      if (error is String && serverCodes.contains(error)) {
        return ImageUploadError(error);
      }
    }
    if (status == 401) return const ImageUploadError('gateway_unauthorized');
    if (status == 404) return const ImageUploadError('function_missing');
    return const ImageUploadError('server_error');
  }

  @override
  String toString() => 'ImageUploadError($code)';
}
