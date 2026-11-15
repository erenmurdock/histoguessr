import 'image_variant.dart';

/// Thrown when the public base URL is missing or malformed.
class ImageStorageConfigException implements Exception {
  const ImageStorageConfigException(this.message);

  final String message;

  @override
  String toString() => 'ImageStorageConfigException: $message';
}

/// Thrown when a storage key does not match the database rule.
class InvalidStorageKeyException implements Exception {
  const InvalidStorageKeyException(this.key);

  final String key;

  @override
  String toString() =>
      'InvalidStorageKeyException: not a valid storage key: "$key"';
}

/// Builds public image URLs: `<base>/<variant prefix>/<storage_key>`.
///
/// The key rule mirrors `images_storage_key_format` in the A2.1 migration:
/// 32 lower-case hex chars + one of webp|jpg|jpeg|png|avif.
class ImageUrlBuilder {
  /// [baseUrl] is the public bucket address (no secret).
  factory ImageUrlBuilder(String baseUrl) {
    return ImageUrlBuilder._(_normalizeBase(baseUrl));
  }

  /// Reads `--dart-define=R2_PUBLIC_BASE_URL=...`.
  factory ImageUrlBuilder.fromEnvironment() =>
      ImageUrlBuilder(const String.fromEnvironment(envName));

  const ImageUrlBuilder._(this._base);

  static const String envName = 'R2_PUBLIC_BASE_URL';

  static final RegExp _keyPattern = RegExp(
    r'^[0-9a-f]{32}\.(webp|jpg|jpeg|png|avif)$',
  );

  static const String _missingHelp =
      '$envName tanımlı değil veya geçersiz; uygulamayı '
      '--dart-define=$envName=https://... ile çalıştırın.';

  final String _base;

  /// The normalized base address (no trailing slash).
  String get baseUrl => _base;

  static bool isValidStorageKey(String key) => _keyPattern.hasMatch(key);

  Uri urlFor(String storageKey, {ImageVariant variant = ImageVariant.full}) {
    if (!isValidStorageKey(storageKey)) {
      throw InvalidStorageKeyException(storageKey);
    }
    return Uri.parse('$_base/${variant.prefix}/$storageKey');
  }

  static String _normalizeBase(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) throw const ImageStorageConfigException(_missingHelp);
    final uri = Uri.tryParse(trimmed);
    final ok =
        uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty &&
        !uri.hasQuery &&
        !uri.hasFragment;
    if (!ok) {
      throw ImageStorageConfigException('"$raw": $_missingHelp');
    }
    return trimmed.replaceAll(RegExp(r'/+$'), '');
  }
}
