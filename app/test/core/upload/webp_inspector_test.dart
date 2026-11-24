import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/upload/upload_rules.dart';
import 'package:histoguessr/core/upload/webp_inspector.dart';

/// The vectors shared with the Edge Function's TypeScript inspector (K9:
/// Deno is not installed, these Dart tests are the required ones).
Map<String, dynamic> _loadVectors() {
  final file = File('../supabase/functions/_shared/testdata/webp_vectors.json');
  return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
}

void main() {
  final data = _loadVectors();
  final vectors = (data['vectors'] as List).cast<Map<String, dynamic>>();
  final pairs = (data['pair_cases'] as List).cast<Map<String, dynamic>>();

  test('the vector file covers the required cases', () {
    final names = vectors.map((v) => v['name']).toSet();
    for (final required in [
      'vp8_simple',
      'vp8l_simple',
      'vp8x_alpha',
      'exif',
      'xmp',
      'iccp',
      'animated',
      'riff_size_too_big',
      'riff_size_too_small',
      'unknown_chunk',
      'wrong_dimensions',
      'polyglot_trailing',
      'polyglot_in_riff',
      'chrome_canvas_iccp',
    ]) {
      expect(names, contains(required));
    }
  });

  group('inspectWebp (shared vectors)', () {
    for (final v in vectors) {
      test('${v['name']}: ${v['note']}', () {
        final bytes = Uint8List.fromList(base64Decode(v['data'] as String));
        final expected = v['expect'] as Map<String, dynamic>;
        final result = inspectWebp(bytes);
        if (expected['ok'] == true) {
          expect(result.isOk, isTrue, reason: '${result.problem}');
          expect(result.width, expected['width']);
          expect(result.height, expected['height']);
        } else {
          expect(result.problem?.code, expected['error']);
        }
      });
    }
  });

  group('stripIccProfile (browser output, shared strip_cases)', () {
    final strips = (data['strip_cases'] as List).cast<Map<String, dynamic>>();
    for (final v in strips) {
      test('${v['name']}: ${v['note']}', () {
        final bytes = Uint8List.fromList(base64Decode(v['data'] as String));
        final expected = v['expect'] as Map<String, dynamic>;
        final cleaned = stripIccProfile(bytes);
        final result = inspectWebp(cleaned);
        if (expected['ok'] == true) {
          expect(result.isOk, isTrue, reason: '${result.problem}');
          expect(result.width, expected['width']);
          expect(result.height, expected['height']);
          // No ICCP chunk and no ICC flag left, and the result is stable.
          expect(_fourCcs(cleaned), isNot(contains('ICCP')));
          expect(stripIccProfile(cleaned), cleaned);
        } else {
          expect(result.problem?.code, expected['error']);
        }
      });
    }

    test('real Chrome output: server rules refuse it, the strip fixes it', () {
      final v = vectors.firstWhere((v) => v['name'] == 'chrome_canvas_iccp');
      final bytes = Uint8List.fromList(base64Decode(v['data'] as String));
      expect(_fourCcs(bytes), ['VP8X', 'ICCP', 'VP8 ']);
      expect(inspectWebp(bytes).problem, WebpProblem.metadata);
      final cleaned = stripIccProfile(bytes);
      expect(_fourCcs(cleaned), ['VP8X', 'VP8 ']);
      expect(cleaned[20], 0, reason: 'VP8X flags cleared');
      expect(inspectWebp(cleaned).isOk, isTrue);
    });

    test('files without ICCP or not well formed are returned as they are', () {
      for (final v in vectors) {
        final bytes = Uint8List.fromList(base64Decode(v['data'] as String));
        if (_fourCcs(bytes).contains('ICCP') &&
            (v['expect'] as Map)['error'] == 'webp_metadata' &&
            v['name'] == 'chrome_canvas_iccp') {
          continue;
        }
        final cleaned = stripIccProfile(bytes);
        final hadIccp = _fourCcs(bytes).contains('ICCP');
        if (!hadIccp) expect(cleaned, same(bytes), reason: '${v['name']}');
      }
    });
  });

  group('uploadPairProblem (shared vectors)', () {
    for (final c in pairs) {
      test(c['name'] as String, () {
        final full = (c['full'] as List).cast<int>();
        final thumb = (c['thumb'] as List).cast<int>();
        expect(
          uploadPairProblem(
            full: (full[0], full[1]),
            thumb: (thumb[0], thumb[1]),
            bytesFull: c['bytes_full'] as int,
            bytesThumb: c['bytes_thumb'] as int,
          ),
          c['expect'],
        );
      });
    }
  });

  group('fitWithin', () {
    test('never upscales', () {
      expect(fitWithin(1200, 800, 1600), (1200, 800));
      expect(fitWithin(300, 200, 480), (300, 200));
    });

    test('keeps the ratio with integer rounding', () {
      expect(fitWithin(4000, 3000, 1600), (1600, 1200));
      expect(fitWithin(1600, 1067, 480), (480, 320));
      expect(fitWithin(3000, 4500, 1600), (1067, 1600));
      expect(fitWithin(10000, 1, 480), (480, 1));
    });
  });

  test('looksLikeWebp tells another format from a broken WebP', () {
    expect(
      looksLikeWebp(Uint8List.fromList(utf8.encode('\x89PNG....'))),
      isFalse,
    );
    final riff = Uint8List.fromList([
      ...ascii.encode('RIFF'),
      0,
      0,
      0,
      0,
      ...ascii.encode('WEBP'),
    ]);
    expect(looksLikeWebp(riff), isTrue);
  });
}

/// Chunk fourCCs of a (well-formed enough) WebP, in order.
List<String> _fourCcs(Uint8List b) {
  final out = <String>[];
  var off = 12;
  while (off + 8 <= b.length) {
    out.add(ascii.decode(b.sublist(off, off + 4)));
    final size = b[off + 4] | (b[off + 5] << 8) | (b[off + 6] << 16);
    off += 8 + size + (size & 1);
  }
  return out;
}
