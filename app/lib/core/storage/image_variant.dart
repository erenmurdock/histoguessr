/// Stored size variants of one image. The prefix is the first path segment of
/// the R2 object name: `<prefix>/<storage_key>`.
enum ImageVariant {
  /// Full size (long edge at most 1600 px).
  full('full'),

  /// Small preview (long edge at most 480 px, same aspect ratio).
  thumb('thumb');

  const ImageVariant(this.prefix);

  final String prefix;
}
