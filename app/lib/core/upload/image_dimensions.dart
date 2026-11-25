import 'dart:typed_data';

/// Pixel size of an image (A8.4), as the game would show it: the EXIF
/// orientation of a JPEG is already applied (5–8 swap width and height).
class ImageSize {
  const ImageSize(this.width, this.height);

  final int width;
  final int height;

  int get longSide => width > height ? width : height;

  @override
  bool operator ==(Object other) =>
      other is ImageSize && other.width == width && other.height == height;

  @override
  int get hashCode => Object.hash(width, height);

  @override
  String toString() => '${width}x$height';
}

/// What a header read found.
class DimensionProbe {
  const DimensionProbe.found(ImageSize this.size)
    : needsMore = false,
      recognized = true;
  const DimensionProbe.needMore()
    : size = null,
      needsMore = true,
      recognized = true;
  const DimensionProbe.unknown()
    : size = null,
      needsMore = false,
      recognized = false;

  /// The size, when the header held it.
  final ImageSize? size;

  /// The format is recognised but the bytes ended before the size: read more.
  final bool needsMore;

  /// False for a format this reader does not know (HEIC, AVIF, damaged file).
  final bool recognized;
}

/// Reads the pixel size from the first bytes of a JPEG, PNG or WebP file
/// without decoding it. [complete] says whether [b] is the whole file; when
/// it is not and the size has not shown up yet, [DimensionProbe.needsMore]
/// asks for a longer prefix.
DimensionProbe probeImageSize(Uint8List b, {required bool complete}) {
  if (b.length >= 2 && b[0] == 0xFF && b[1] == 0xD8) {
    return _jpeg(b, complete);
  }
  if (b.length >= 8 &&
      b[0] == 0x89 &&
      b[1] == 0x50 &&
      b[2] == 0x4E &&
      b[3] == 0x47) {
    return _png(b, complete);
  }
  if (b.length >= 12 && _tag(b, 0, 'RIFF') && _tag(b, 8, 'WEBP')) {
    return _webp(b, complete);
  }
  if (!complete && b.length < 12) return const DimensionProbe.needMore();
  return const DimensionProbe.unknown();
}

bool _tag(Uint8List b, int at, String s) {
  if (at + s.length > b.length) return false;
  for (var i = 0; i < s.length; i++) {
    if (b[at + i] != s.codeUnitAt(i)) return false;
  }
  return true;
}

int _be16(Uint8List b, int at) => (b[at] << 8) | b[at + 1];
int _be32(Uint8List b, int at) =>
    (b[at] << 24) | (b[at + 1] << 16) | (b[at + 2] << 8) | b[at + 3];
int _le16(Uint8List b, int at) => b[at] | (b[at + 1] << 8);

DimensionProbe _short(bool complete) =>
    complete ? const DimensionProbe.unknown() : const DimensionProbe.needMore();

DimensionProbe _png(Uint8List b, bool complete) {
  if (b.length < 24) return _short(complete);
  if (!_tag(b, 12, 'IHDR')) return const DimensionProbe.unknown();
  final w = _be32(b, 16);
  final h = _be32(b, 20);
  if (w <= 0 || h <= 0) return const DimensionProbe.unknown();
  return DimensionProbe.found(ImageSize(w, h));
}

DimensionProbe _webp(Uint8List b, bool complete) {
  if (b.length < 30) return _short(complete);
  if (_tag(b, 12, 'VP8X')) {
    final w = 1 + (b[24] | (b[25] << 8) | (b[26] << 16));
    final h = 1 + (b[27] | (b[28] << 8) | (b[29] << 16));
    return DimensionProbe.found(ImageSize(w, h));
  }
  if (_tag(b, 12, 'VP8L')) {
    if (b[20] != 0x2F) return const DimensionProbe.unknown();
    final w = 1 + (b[21] | ((b[22] & 0x3F) << 8));
    final h = 1 + ((b[22] >> 6) | (b[23] << 2) | ((b[24] & 0x0F) << 10));
    return DimensionProbe.found(ImageSize(w, h));
  }
  if (_tag(b, 12, 'VP8 ')) {
    if (b[23] != 0x9D || b[24] != 0x01 || b[25] != 0x2A) {
      return const DimensionProbe.unknown();
    }
    final w = _le16(b, 26) & 0x3FFF;
    final h = _le16(b, 28) & 0x3FFF;
    if (w == 0 || h == 0) return const DimensionProbe.unknown();
    return DimensionProbe.found(ImageSize(w, h));
  }
  return const DimensionProbe.unknown();
}

DimensionProbe _jpeg(Uint8List b, bool complete) {
  var i = 2;
  var orientation = 1;
  while (true) {
    // Find the next marker: 0xFF followed by a non-0xFF, non-0 byte.
    while (i < b.length && b[i] != 0xFF) {
      i++;
    }
    while (i < b.length && b[i] == 0xFF) {
      i++;
    }
    if (i >= b.length) return _short(complete);
    final m = b[i];
    i++;
    if (m == 0x00 || m == 0x01 || (m >= 0xD0 && m <= 0xD8)) continue;
    // End of image, or the scan starts without a frame header: no size.
    if (m == 0xD9 || m == 0xDA) return const DimensionProbe.unknown();
    if (i + 2 > b.length) return _short(complete);
    final len = _be16(b, i);
    if (len < 2) return const DimensionProbe.unknown();
    final isSof = m >= 0xC0 && m <= 0xCF && m != 0xC4 && m != 0xC8 && m != 0xCC;
    if (isSof) {
      if (i + 7 > b.length) return _short(complete);
      final h = _be16(b, i + 3);
      final w = _be16(b, i + 5);
      if (w == 0 || h == 0) return const DimensionProbe.unknown();
      final swap = orientation >= 5 && orientation <= 8;
      return DimensionProbe.found(swap ? ImageSize(h, w) : ImageSize(w, h));
    }
    if (m == 0xE1) {
      // APP1: the EXIF orientation may be in it.
      final end = i + len;
      if (end > b.length) {
        // The segment is cut off; the orientation is unknown yet.
        return _short(complete);
      }
      orientation = _exifOrientation(b, i + 2, end) ?? orientation;
    }
    i += len;
  }
}

/// EXIF orientation (1–8) from an APP1 segment body [from, end); null when
/// there is none.
int? _exifOrientation(Uint8List b, int from, int end) {
  if (end - from < 14 || !_tag(b, from, 'Exif') || b[from + 4] != 0) {
    return null;
  }
  final t = from + 6; // TIFF header
  final little = b[t] == 0x49 && b[t + 1] == 0x49;
  if (!little && !(b[t] == 0x4D && b[t + 1] == 0x4D)) return null;
  int u16(int at) => little ? _le16(b, at) : _be16(b, at);
  int u32(int at) => little
      ? b[at] | (b[at + 1] << 8) | (b[at + 2] << 16) | (b[at + 3] << 24)
      : _be32(b, at);
  if (t + 8 > end) return null;
  final ifd = t + u32(t + 4);
  if (ifd + 2 > end) return null;
  final count = u16(ifd);
  for (var k = 0; k < count; k++) {
    final e = ifd + 2 + k * 12;
    if (e + 12 > end) return null;
    if (u16(e) == 0x0112) {
      final v = u16(e + 8);
      return v >= 1 && v <= 8 ? v : null;
    }
  }
  return null;
}
