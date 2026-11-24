import 'dart:convert';
import 'dart:typed_data';

/// Why a file is not an acceptable WebP (same codes as the upload Edge
/// Function, `supabase/functions/_shared/webp.ts`).
enum WebpProblem {
  invalid('invalid_webp'),
  metadata('webp_metadata'),
  animated('webp_animated');

  const WebpProblem(this.code);

  final String code;
}

/// Result of [inspectWebp]: either a size or a [problem].
class WebpInspection {
  const WebpInspection.ok(this.width, this.height) : problem = null;
  const WebpInspection.refused(WebpProblem this.problem)
    : width = 0,
      height = 0;

  final int width;
  final int height;
  final WebpProblem? problem;

  bool get isOk => problem == null;
}

const _maxChunks = 32;
const _metadataChunks = {'ICCP', 'EXIF', 'XMP '};
const _animationChunks = {'ANIM', 'ANMF'};
const _flagIcc = 0x20;
const _flagAlpha = 0x10;
const _flagExif = 0x08;
const _flagXmp = 0x04;
const _flagAnimation = 0x02;
const _flagReserved = 0xc1;

const _invalid = WebpInspection.refused(WebpProblem.invalid);

/// Checks a WebP file the way the upload Edge Function does (A8.3b), rule for
/// rule with `supabase/functions/_shared/webp.ts`; both are tested against
/// `supabase/functions/_shared/testdata/webp_vectors.json`.
///
/// Reads the RIFF container and frame headers only (no pixel decoding).
/// Accepts one `VP8 ` / `VP8L` chunk, or `VP8X` (alpha flag only) + optional
/// `ALPH` + one frame whose size equals the canvas. Refuses metadata, animation,
/// unknown chunks, trailing bytes and a RIFF size that is not the file size.
WebpInspection inspectWebp(Uint8List b) {
  final len = b.length;
  if (len < 20) return _invalid;
  if (_tag(b, 0) != 'RIFF' || _tag(b, 8) != 'WEBP') return _invalid;
  if (_u32(b, 4) != len - 8) return _invalid;

  final chunks = <_Chunk>[];
  var off = 12;
  while (off < len) {
    if (len - off < 8) return _invalid;
    final size = _u32(b, off + 4);
    final start = off + 8;
    final end = start + size;
    if (end > len) return _invalid;
    final next = end + (size & 1);
    if (next > len) return _invalid;
    chunks.add(_Chunk(_tag(b, off), start, size));
    if (chunks.length > _maxChunks) return _invalid;
    off = next;
  }

  if (chunks.any((c) => _metadataChunks.contains(c.fourcc))) {
    return const WebpInspection.refused(WebpProblem.metadata);
  }
  if (chunks.any((c) => _animationChunks.contains(c.fourcc))) {
    return const WebpInspection.refused(WebpProblem.animated);
  }

  final first = chunks.first;
  if (first.fourcc == 'VP8 ' || first.fourcc == 'VP8L') {
    if (chunks.length != 1) return _invalid;
    final size = _frameSize(b, first);
    return size == null ? _invalid : WebpInspection.ok(size.$1, size.$2);
  }
  if (first.fourcc != 'VP8X' || first.size != 10) return _invalid;

  final s = first.start;
  final flags = b[s];
  if (flags & (_flagIcc | _flagExif | _flagXmp) != 0) {
    return const WebpInspection.refused(WebpProblem.metadata);
  }
  if (flags & _flagAnimation != 0) {
    return const WebpInspection.refused(WebpProblem.animated);
  }
  if (flags & _flagReserved != 0) return _invalid;
  if (b[s + 1] != 0 || b[s + 2] != 0 || b[s + 3] != 0) return _invalid;
  final canvasW = _u24(b, s + 4) + 1;
  final canvasH = _u24(b, s + 7) + 1;

  final rest = chunks.sublist(1);
  final _Chunk frame;
  if (rest.length == 2 &&
      rest[0].fourcc == 'ALPH' &&
      rest[1].fourcc == 'VP8 ') {
    if (flags & _flagAlpha == 0 || rest[0].size < 1) return _invalid;
    frame = rest[1];
  } else if (rest.length == 1 &&
      (rest[0].fourcc == 'VP8 ' || rest[0].fourcc == 'VP8L')) {
    frame = rest[0];
  } else {
    return _invalid;
  }
  final size = _frameSize(b, frame);
  if (size == null || size.$1 != canvasW || size.$2 != canvasH) {
    return _invalid;
  }
  return WebpInspection.ok(canvasW, canvasH);
}

/// Removes the `ICCP` colour-profile chunk (and the VP8X ICC flag) from a
/// WebP that the browser's canvas encoder produced (A8.3b fix).
///
/// Why: Chrome writes `VP8X (ICC flag) + ICCP (sRGB profile) + VP8` even for
/// an opaque sRGB canvas; the server (rightly) refuses any ICCP. The pixels
/// are already sRGB (the canvas is sRGB), so dropping the profile is correct
/// and is what the upload pipeline wants (no metadata in stored files).
///
/// Deliberately narrow: only a well-formed file (RIFF size == file size, whole
/// chunks) that starts with `VP8X` and contains `ICCP` is rewritten. Every
/// other chunk (EXIF, XMP, ANIM, unknown, frames) and every other VP8X flag is
/// kept as is, so [inspectWebp] still refuses them afterwards; malformed,
/// truncated or polyglot input is returned unchanged. The VP8X chunk stays
/// (flags cleared), so the canvas-size check is not bypassed.
Uint8List stripIccProfile(Uint8List b) {
  final len = b.length;
  if (len < 20 || _tag(b, 0) != 'RIFF' || _tag(b, 8) != 'WEBP') return b;
  if (_u32(b, 4) != len - 8) return b;

  final chunks = <_Chunk>[];
  var off = 12;
  while (off < len) {
    if (len - off < 8) return b;
    final size = _u32(b, off + 4);
    final start = off + 8;
    final end = start + size;
    if (end > len) return b;
    final next = end + (size & 1);
    if (next > len) return b;
    chunks.add(_Chunk(_tag(b, off), start, size));
    if (chunks.length > _maxChunks) return b;
    off = next;
  }
  if (chunks.isEmpty || !chunks.any((c) => c.fourcc == 'ICCP')) return b;
  final first = chunks.first;
  if (first.fourcc != 'VP8X' || first.size != 10) return b;

  final out = BytesBuilder(copy: false);
  for (final c in chunks) {
    if (c.fourcc == 'ICCP') continue;
    final payload = Uint8List.fromList(b.sublist(c.start, c.start + c.size));
    if (c == first) payload[0] = payload[0] & ~_flagIcc & 0xff;
    out.add(ascii.encode(c.fourcc));
    out.add(_le32(c.size));
    out.add(payload);
    if (c.size & 1 == 1) out.addByte(0);
  }
  final body = out.takeBytes();
  final file = BytesBuilder(copy: false)
    ..add(ascii.encode('RIFF'))
    ..add(_le32(body.length + 4))
    ..add(ascii.encode('WEBP'))
    ..add(body);
  return file.takeBytes();
}

Uint8List _le32(int v) => Uint8List.fromList([
  v & 0xff,
  (v >> 8) & 0xff,
  (v >> 16) & 0xff,
  (v >> 24) & 0xff,
]);

/// True when [b] at least starts like a RIFF/WEBP file (used to tell "the
/// browser produced another format" from "the WebP is malformed").
bool looksLikeWebp(Uint8List b) =>
    b.length >= 12 && _tag(b, 0) == 'RIFF' && _tag(b, 8) == 'WEBP';

class _Chunk {
  const _Chunk(this.fourcc, this.start, this.size);

  final String fourcc;
  final int start;
  final int size;
}

(int, int)? _frameSize(Uint8List b, _Chunk c) {
  final s = c.start;
  if (c.fourcc == 'VP8 ') {
    if (c.size < 10) return null;
    if (b[s] & 0x01 != 0) return null; // must be a key frame
    final partition = (b[s] | (b[s + 1] << 8) | (b[s + 2] << 16)) >> 5;
    if (partition > c.size - 10) return null;
    if (b[s + 3] != 0x9d || b[s + 4] != 0x01 || b[s + 5] != 0x2a) return null;
    final w = _u16(b, s + 6) & 0x3fff;
    final h = _u16(b, s + 8) & 0x3fff;
    if (w == 0 || h == 0) return null;
    return (w, h);
  }
  if (c.fourcc == 'VP8L') {
    if (c.size < 5) return null;
    if (b[s] != 0x2f) return null;
    final bits = _u32(b, s + 1);
    if (bits >> 29 != 0) return null; // version must be 0
    return ((bits & 0x3fff) + 1, ((bits >> 14) & 0x3fff) + 1);
  }
  return null;
}

int _u16(Uint8List b, int o) => b[o] | (b[o + 1] << 8);

int _u24(Uint8List b, int o) => b[o] | (b[o + 1] << 8) | (b[o + 2] << 16);

int _u32(Uint8List b, int o) =>
    b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24);

String _tag(Uint8List b, int o) =>
    String.fromCharCodes([b[o], b[o + 1], b[o + 2], b[o + 3]]);
