import 'dart:async';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../api/game_error.dart';
import '../api/json_reader.dart';
import 'upload_error.dart';

/// A finished upload: the reservation is completed and both files are in R2.
/// Pass [uploadId] to `adminCreateImage` / `adminUpdateImage` (A8.3a).
class UploadedImage {
  const UploadedImage({
    required this.uploadId,
    required this.storageKey,
    required this.width,
    required this.height,
    this.bytesFull,
    this.bytesThumb,
  });

  factory UploadedImage.fromJson(Object? json) {
    final r = JsonReader.root(json);
    return UploadedImage(
      uploadId: r.string('upload_id'),
      storageKey: r.string('storage_key'),
      width: r.integer('width'),
      height: r.integer('height'),
    );
  }

  final String uploadId;
  final String storageKey;
  final int width;
  final int height;

  /// Sizes of the two files as sent (A8.3c; set by the upload service).
  final int? bytesFull;
  final int? bytesThumb;

  UploadedImage withBytes({required int full, required int thumb}) =>
      UploadedImage(
        uploadId: uploadId,
        storageKey: storageKey,
        width: width,
        height: height,
        bytesFull: full,
        bytesThumb: thumb,
      );
}

/// Sends the two prepared WebP files to the `admin-upload` Edge Function.
/// Throws [ImageUploadError]. Tests use a fake.
abstract interface class ImageUploadApi {
  Future<UploadedImage> upload({
    required Uint8List full,
    required Uint8List thumb,
  });
}

/// One multipart call; the signature of `FunctionsClient.invoke` it needs.
typedef FunctionInvoker = Future<sb.FunctionResponse> Function(
  String functionName,
  List<sb.MultipartFile> files,
);

class SupabaseImageUploadApi implements ImageUploadApi {
  const SupabaseImageUploadApi(this._invoke);

  /// The Supabase client adds the signed-in user's JWT and the apikey.
  factory SupabaseImageUploadApi.fromClient(sb.SupabaseClient client) =>
      SupabaseImageUploadApi(
        (name, files) => client.functions.invoke(name, files: files),
      );

  static const functionName = 'admin-upload';

  final FunctionInvoker _invoke;

  @override
  Future<UploadedImage> upload({
    required Uint8List full,
    required Uint8List thumb,
  }) async {
    final sb.FunctionResponse response;
    try {
      response = await _invoke(functionName, [
        sb.MultipartFile.fromBytes('full', full, filename: 'full.webp'),
        sb.MultipartFile.fromBytes('thumb', thumb, filename: 'thumb.webp'),
      ]);
    } on sb.FunctionsFetchException {
      throw const ImageUploadError('network_error');
    } on sb.FunctionException catch (e) {
      throw ImageUploadError.fromResponse(e.status, e.details);
    } catch (e) {
      // A blocked CORS preflight also surfaces as a transport error.
      throw GameError.fromException(e) is NetworkError
          ? const ImageUploadError('network_error')
          : const ImageUploadError('unknown');
    }
    try {
      return UploadedImage.fromJson(response.data);
    } on ApiParseException {
      throw const ImageUploadError('parse_error');
    }
  }
}
