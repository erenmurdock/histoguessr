import 'dart:typed_data';

import 'upload_rules.dart';
import 'webp_inspector.dart';

/// Human-readable structure of a WebP file for the developer page
/// (DEV_PAGE=upload): chunk order, sizes, VP8X flags, RIFF size field versus
/// the expected value and the inspector's verdict. Reads structure only; never
/// prints file content.
String describeWebp(Uint8List b) {
  final buf = StringBuffer();
  final len = b.length;
  buf.write('bayt=$len');
  if (len < 12) return '$buf (çok kısa)';
  final riffSize = _u32(b, 4);
  buf.write(
    '  RIFF=${_tag(b, 0)}/${_tag(b, 8)}'
    '  riff_alani=$riffSize  beklenen=${len - 8}'
    '${riffSize == len - 8 ? '' : '  (UYMUYOR)'}',
  );

  final parts = <String>[];
  var off = 12;
  var vp8xFlags = -1;
  while (off + 8 <= len && parts.length < 40) {
    final tag = _tag(b, off);
    final size = _u32(b, off + 4);
    final pad = size & 1;
    final fits = off + 8 + size + pad <= len;
    parts.add(
      '$tag:$size${pad == 1 ? '+1dolgu' : ''}${fits ? '' : '(TAŞIYOR)'}',
    );
    if (tag == 'VP8X' && size == 10 && off + 18 <= len) {
      vp8xFlags = b[off + 8];
      final w = (b[off + 12] | (b[off + 13] << 8) | (b[off + 14] << 16)) + 1;
      final h = (b[off + 15] | (b[off + 16] << 8) | (b[off + 17] << 16)) + 1;
      parts.add('[VP8X bayrak=0x${vp8xFlags.toRadixString(16)} tuval=${w}x$h]');
    }
    if (!fits) break;
    off += 8 + size + pad;
  }
  buf.write('\n  parçalar: ${parts.join(' → ')}');
  if (off != len) buf.write('  (artan bayt: ${len - off})');

  final result = inspectWebp(b);
  buf.write(
    '\n  denetleyici: ${result.isOk ? 'KABUL ${result.width}x${result.height}' : 'RET ${result.problem!.code}'}',
  );
  return buf.toString();
}

/// Numbers behind the full/thumb pair rule (sizes, expected thumb size, byte
/// counts, verdict).
String describePair({
  required (int, int) full,
  required (int, int) thumb,
  required int bytesFull,
  required int bytesThumb,
}) {
  final expected = fitWithin(full.$1, full.$2, UploadRules.thumbMaxSide);
  final verdict = uploadPairProblem(
    full: full,
    thumb: thumb,
    bytesFull: bytesFull,
    bytesThumb: bytesThumb,
  );
  return 'full=${full.$1}x${full.$2} thumb=${thumb.$1}x${thumb.$2} '
      'beklenen_thumb=${expected.$1}x${expected.$2} (±1) '
      'bayt_full=$bytesFull (en çok ${UploadRules.maxFullBytes}) '
      'bayt_thumb=$bytesThumb (en çok ${UploadRules.maxThumbBytes})\n'
      '  oran_kontrolü: ${verdict ?? 'GEÇTİ'}';
}

int _u32(Uint8List b, int o) =>
    b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24);

String _tag(Uint8List b, int o) =>
    String.fromCharCodes([b[o], b[o + 1], b[o + 2], b[o + 3]]);
