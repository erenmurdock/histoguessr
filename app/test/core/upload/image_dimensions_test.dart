import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/upload/image_dimensions.dart';

/// A minimal JPEG: SOI, an optional EXIF APP1 with an orientation, then a
/// baseline frame header of [w] x [h] and the end marker.
Uint8List jpeg(int w, int h, {int? orientation, bool bigEndian = false}) {
  final out = <int>[0xFF, 0xD8];
  if (orientation != null) {
    int u16(int v) => v;
    final tiff = <int>[
      if (bigEndian) ...[
        0x4D,
        0x4D,
        0x00,
        0x2A,
        0,
        0,
        0,
        8,
      ] else ...[
        0x49,
        0x49,
        0x2A,
        0x00,
        8,
        0,
        0,
        0,
      ],
      // One entry: tag 0x0112, SHORT, count 1, value.
      if (bigEndian) ...[
        0,
        1,
        0x01,
        0x12,
        0,
        3,
        0,
        0,
        0,
        1,
        0,
        u16(orientation),
        0,
        0,
      ] else ...[
        1,
        0,
        0x12,
        0x01,
        3,
        0,
        1,
        0,
        0,
        0,
        u16(orientation),
        0,
        0,
        0,
      ],
      0, 0, 0, 0,
    ];
    final body = [0x45, 0x78, 0x69, 0x66, 0, 0, ...tiff];
    final len = body.length + 2;
    out.addAll([0xFF, 0xE1, len >> 8, len & 0xFF, ...body]);
  }
  out.addAll([
    0xFF, 0xC0, 0x00, 0x11, 0x08, //
    h >> 8, h & 0xFF, w >> 8, w & 0xFF,
    0x03, 0x01, 0x22, 0x00, 0x02, 0x11, 0x01, 0x03, 0x11, 0x01,
    0xFF, 0xD9,
  ]);
  return Uint8List.fromList(out);
}

Uint8List png(int w, int h) {
  final b = ByteData(33);
  final bytes = b.buffer.asUint8List();
  bytes.setAll(0, [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  b.setUint32(8, 13);
  bytes.setAll(12, 'IHDR'.codeUnits);
  b.setUint32(16, w);
  b.setUint32(20, h);
  return bytes;
}

Uint8List webpLossy(int w, int h) {
  final b = Uint8List(40);
  b.setAll(0, 'RIFF'.codeUnits);
  b.setAll(8, 'WEBP'.codeUnits);
  b.setAll(12, 'VP8 '.codeUnits);
  b.setAll(23, [0x9D, 0x01, 0x2A]);
  b[26] = w & 0xFF;
  b[27] = (w >> 8) & 0x3F;
  b[28] = h & 0xFF;
  b[29] = (h >> 8) & 0x3F;
  return b;
}

Uint8List webpLossless(int w, int h) {
  final b = Uint8List(40);
  b.setAll(0, 'RIFF'.codeUnits);
  b.setAll(8, 'WEBP'.codeUnits);
  b.setAll(12, 'VP8L'.codeUnits);
  b[20] = 0x2F;
  final wm = w - 1;
  final hm = h - 1;
  b[21] = wm & 0xFF;
  b[22] = ((wm >> 8) & 0x3F) | ((hm & 0x03) << 6);
  b[23] = (hm >> 2) & 0xFF;
  b[24] = (hm >> 10) & 0x0F;
  return b;
}

Uint8List webpExtended(int w, int h) {
  final b = Uint8List(40);
  b.setAll(0, 'RIFF'.codeUnits);
  b.setAll(8, 'WEBP'.codeUnits);
  b.setAll(12, 'VP8X'.codeUnits);
  final wm = w - 1;
  final hm = h - 1;
  b.setAll(24, [wm & 0xFF, (wm >> 8) & 0xFF, (wm >> 16) & 0xFF]);
  b.setAll(27, [hm & 0xFF, (hm >> 8) & 0xFF, (hm >> 16) & 0xFF]);
  return b;
}

void main() {
  ImageSize? size(Uint8List b, {bool complete = true}) =>
      probeImageSize(b, complete: complete).size;

  group('JPEG', () {
    test('size from the frame header', () {
      expect(size(jpeg(1600, 1066)), const ImageSize(1600, 1066));
      expect(size(jpeg(3000, 2000)), const ImageSize(3000, 2000));
    });

    test('EXIF orientation 5-8 swaps width and height, 1-4 does not', () {
      for (final o in [5, 6, 7, 8]) {
        expect(
          size(jpeg(3000, 2000, orientation: o)),
          const ImageSize(2000, 3000),
          reason: 'orientation $o',
        );
      }
      for (final o in [1, 2, 3, 4]) {
        expect(
          size(jpeg(3000, 2000, orientation: o)),
          const ImageSize(3000, 2000),
          reason: 'orientation $o',
        );
      }
    });

    test('big-endian EXIF is read too', () {
      expect(
        size(jpeg(3000, 2000, orientation: 6, bigEndian: true)),
        const ImageSize(2000, 3000),
      );
    });

    test('a cut-off prefix asks for more, a complete one is unknown', () {
      final bytes = jpeg(1600, 1066, orientation: 6);
      final cut = Uint8List.sublistView(bytes, 0, 12);
      final p = probeImageSize(cut, complete: false);
      expect(p.needsMore, isTrue);
      expect(p.size, isNull);
      final q = probeImageSize(cut, complete: true);
      expect(q.needsMore, isFalse);
      expect(q.recognized, isFalse);
    });

    test('end marker before a frame header = unknown', () {
      final p = probeImageSize(
        Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]),
        complete: true,
      );
      expect(p.size, isNull);
      expect(p.recognized, isFalse);
    });
  });

  test('PNG', () {
    expect(size(png(2048, 1365)), const ImageSize(2048, 1365));
    expect(
      probeImageSize(png(10, 10).sublist(0, 14), complete: false).needsMore,
      isTrue,
    );
  });

  group('WebP', () {
    test('lossy, lossless and extended', () {
      expect(size(webpLossy(1600, 1066)), const ImageSize(1600, 1066));
      expect(size(webpLossless(1234, 987)), const ImageSize(1234, 987));
      expect(size(webpExtended(4000, 3000)), const ImageSize(4000, 3000));
    });
  });

  group('unknown formats', () {
    test('HEIC-like and random bytes are not recognised', () {
      final heic = Uint8List.fromList([
        0, 0, 0, 24, 0x66, 0x74, 0x79, 0x70, 0x68, 0x65, 0x69, 0x63, //
        0, 0, 0, 0, 0x6D, 0x69, 0x66, 0x31, 0x68, 0x65, 0x69, 0x63,
      ]);
      final p = probeImageSize(heic, complete: true);
      expect(p.recognized, isFalse);
      expect(p.size, isNull);
      expect(
        probeImageSize(
          Uint8List.fromList(List.filled(40, 7)),
          complete: true,
        ).recognized,
        isFalse,
      );
    });

    test('too few bytes of a partial read ask for more', () {
      expect(
        probeImageSize(
          Uint8List.fromList([1, 2, 3]),
          complete: false,
        ).needsMore,
        isTrue,
      );
      expect(
        probeImageSize(
          Uint8List.fromList([1, 2, 3]),
          complete: true,
        ).recognized,
        isFalse,
      );
    });
  });
}
