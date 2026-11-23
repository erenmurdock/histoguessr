import 'dart:typed_data';

/// Header-only WebP (RIFF + one key-frame `VP8 ` chunk) of [width] x
/// [height]; the upload inspector reads headers only, so this passes it.
/// Same builder as `fakeWebp` in `admin-upload/handler_test.ts`.
Uint8List fakeWebp(int width, int height, {int extra = 0}) {
  final payload = Uint8List(10 + extra)
    ..setAll(0, [0x10, 0x00, 0x00, 0x9d, 0x01, 0x2a])
    ..[6] = width & 0xff
    ..[7] = width >> 8
    ..[8] = height & 0xff
    ..[9] = height >> 8;
  final padded = payload.length + (payload.length & 1);
  final out = Uint8List(20 + padded);
  final view = ByteData.sublistView(out);
  out.setAll(0, 'RIFF'.codeUnits);
  view.setUint32(4, out.length - 8, Endian.little);
  out.setAll(8, 'WEBP'.codeUnits);
  out.setAll(12, 'VP8 '.codeUnits);
  view.setUint32(16, payload.length, Endian.little);
  out.setAll(20, payload);
  return out;
}
