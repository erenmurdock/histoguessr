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

/// [fakeWebp] in the shape Chrome's canvas encoder really produces:
/// `VP8X` (ICC flag only) + `ICCP` + `VP8 ` (see `chrome_canvas_iccp` in
/// `webp_vectors.json`).
Uint8List chromeShapedWebp(int width, int height, {int iccSize = 456}) {
  final plain = fakeWebp(width, height);
  final frame = plain.sublist(12); // 'VP8 ' + size + payload (+ pad)
  Uint8List chunk(String tag, List<int> payload) {
    final out = Uint8List(8 + payload.length + (payload.length & 1));
    out.setAll(0, tag.codeUnits);
    ByteData.sublistView(out).setUint32(4, payload.length, Endian.little);
    out.setAll(8, payload);
    return out;
  }

  final vp8x = chunk('VP8X', [
    0x20,
    0,
    0,
    0,
    (width - 1) & 0xff,
    ((width - 1) >> 8) & 0xff,
    0,
    (height - 1) & 0xff,
    ((height - 1) >> 8) & 0xff,
    0,
  ]);
  final iccp = chunk('ICCP', List.filled(iccSize, 7));
  final body = [...'WEBP'.codeUnits, ...vp8x, ...iccp, ...frame];
  final out = Uint8List(8 + body.length);
  out.setAll(0, 'RIFF'.codeUnits);
  ByteData.sublistView(out).setUint32(4, body.length, Endian.little);
  out.setAll(8, body);
  return out;
}
