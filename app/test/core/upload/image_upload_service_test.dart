import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/upload/image_processor.dart';
import 'package:histoguessr/core/upload/image_upload_api.dart';
import 'package:histoguessr/core/upload/image_upload_service.dart';
import 'package:histoguessr/core/upload/upload_error.dart';
import 'package:histoguessr/core/upload/webp_inspector.dart';
import 'package:histoguessr/l10n/admin_l10n.dart';
import 'package:histoguessr/l10n/app_localizations.dart';

import '../../helpers/fake_webp.dart';

class FakeProcessor implements ImageProcessor {
  FakeProcessor(this.result);

  /// A [ProcessedImage], an [Exception] to throw, or a [Completer] to wait on.
  Object result;
  int calls = 0;

  @override
  Future<ProcessedImage> process(Uint8List source) async {
    calls++;
    final r = result;
    if (r is Completer<ProcessedImage>) return r.future;
    if (r is ProcessedImage) return r;
    throw r;
  }
}

class FakeUploadApi implements ImageUploadApi {
  Object result = const UploadedImage(
    uploadId: '11111111-2222-4333-8444-555555555555',
    storageKey: '0123456789abcdef0123456789abcdef.webp',
    width: 1600,
    height: 1000,
  );
  final sent = <(Uint8List, Uint8List)>[];

  @override
  Future<UploadedImage> upload({
    required Uint8List full,
    required Uint8List thumb,
  }) async {
    sent.add((full, thumb));
    final r = result;
    if (r is UploadedImage) return r;
    throw r;
  }
}

ProcessedImage processed({
  (int, int) full = (1600, 1000),
  (int, int) thumb = (480, 300),
  Uint8List? fullBytes,
  Uint8List? thumbBytes,
}) => ProcessedImage(
  full: fullBytes ?? fakeWebp(full.$1, full.$2),
  thumb: thumbBytes ?? fakeWebp(thumb.$1, thumb.$2),
  width: full.$1,
  height: full.$2,
);

Future<String> codeOf(Future<Object?> f) async {
  try {
    await f;
  } on ImageUploadError catch (e) {
    return e.code;
  }
  fail('expected an ImageUploadError');
}

void main() {
  final source = Uint8List.fromList([1, 2, 3]);

  test('processes, checks and uploads both files', () async {
    final processor = FakeProcessor(processed());
    final api = FakeUploadApi();
    final service = ImageUploadService(processor: processor, api: api);
    final result = await service.upload(source);
    expect(result.uploadId, '11111111-2222-4333-8444-555555555555');
    expect(api.sent, hasLength(1));
    expect(api.sent.single.$1, processed().full);
    expect(service.busy, isFalse);
  });

  test(
    'Chrome output (VP8X + ICCP + VP8): ICC stripped, then uploaded',
    () async {
      final api = FakeUploadApi();
      final service = ImageUploadService(
        processor: FakeProcessor(
          processed(
            fullBytes: chromeShapedWebp(1600, 1000),
            thumbBytes: chromeShapedWebp(480, 300, iccSize: 457),
          ),
        ),
        api: api,
      );
      await service.upload(source);
      expect(api.sent, hasLength(1));
      for (final bytes in [api.sent.single.$1, api.sent.single.$2]) {
        expect(String.fromCharCodes(bytes), isNot(contains('ICCP')));
        expect(inspectWebp(bytes).isOk, isTrue);
      }
    },
  );

  test('ICCP next to EXIF still fails: only the profile is dropped', () async {
    final withExif = chromeShapedWebp(1600, 1000);
    // Append an EXIF chunk inside the RIFF.
    final exif = [...'EXIF'.codeUnits, 2, 0, 0, 0, 1, 2];
    final bytes = Uint8List.fromList([...withExif, ...exif]);
    ByteData.sublistView(bytes).setUint32(4, bytes.length - 8, Endian.little);
    final api = FakeUploadApi();
    final service = ImageUploadService(
      processor: FakeProcessor(processed(fullBytes: bytes)),
      api: api,
    );
    expect(await codeOf(service.upload(source)), 'client_output_invalid');
    expect(api.sent, isEmpty);
  });

  test('diagnose describes chunks, flags and the pair rule', () async {
    final service = ImageUploadService(
      processor: FakeProcessor(
        processed(
          fullBytes: chromeShapedWebp(1600, 1000),
          thumbBytes: chromeShapedWebp(480, 300),
        ),
      ),
      api: FakeUploadApi(),
    );
    final report = await service.diagnose(source);
    expect(report, contains('VP8X:10'));
    expect(report, contains('ICCP:456'));
    expect(report, contains('bayrak=0x20'));
    expect(report, contains('RET webp_metadata'));
    expect(report, contains('ICCP temizlendikten sonra'));
    expect(report, contains('KABUL 1600x1000'));
    expect(report, contains('oran_kontrolü: GEÇTİ'));
    expect(report, contains('beklenen_thumb=480x300'));
  });

  test(
    'Safari: the browser refused WebP -> webp_unsupported, no upload',
    () async {
      final api = FakeUploadApi();
      final service = ImageUploadService(
        processor: FakeProcessor(
          const ImageProcessException(ImageProcessFailure.webpUnsupported),
        ),
        api: api,
      );
      expect(await codeOf(service.upload(source)), 'webp_unsupported');
      expect(api.sent, isEmpty);
    },
  );

  test('Safari: PNG bytes returned as "WebP" -> webp_unsupported', () async {
    final png = Uint8List.fromList([
      0x89,
      0x50,
      0x4e,
      0x47,
      ...List.filled(40, 0),
    ]);
    final api = FakeUploadApi();
    final service = ImageUploadService(
      processor: FakeProcessor(processed(fullBytes: png)),
      api: api,
    );
    expect(await codeOf(service.upload(source)), 'webp_unsupported');
    expect(api.sent, isEmpty);
  });

  test('processor failures keep their code', () async {
    for (final failure in ImageProcessFailure.values) {
      final service = ImageUploadService(
        processor: FakeProcessor(ImageProcessException(failure)),
        api: FakeUploadApi(),
      );
      expect(await codeOf(service.upload(source)), failure.code);
    }
  });

  test('an unexpected processor error is decode_failed', () async {
    final service = ImageUploadService(
      processor: FakeProcessor(StateError('boom')),
      api: FakeUploadApi(),
    );
    expect(await codeOf(service.upload(source)), 'decode_failed');
  });

  test('a WebP the server would refuse never leaves the browser', () async {
    final broken = fakeWebp(1600, 1000);
    broken[4] ^= 0x01; // RIFF size no longer matches
    final cases = <ProcessedImage, String>{
      processed(fullBytes: broken): 'client_output_invalid',
      processed(full: (999, 600), thumb: (480, 288)): 'invalid_dimensions',
      processed(thumb: (480, 200)): 'thumb_mismatch',
      processed(fullBytes: fakeWebp(1600, 1000, extra: 3 * 1024 * 1024)):
          'file_too_large',
    };
    for (final entry in cases.entries) {
      final api = FakeUploadApi();
      final service = ImageUploadService(
        processor: FakeProcessor(entry.key),
        api: api,
      );
      expect(await codeOf(service.upload(source)), entry.value);
      expect(api.sent, isEmpty);
    }
  });

  test('server refusals are passed on', () async {
    final api = FakeUploadApi()
      ..result = const ImageUploadError('mfa_required');
    final service = ImageUploadService(
      processor: FakeProcessor(processed()),
      api: api,
    );
    expect(await codeOf(service.upload(source)), 'mfa_required');
    expect(service.busy, isFalse);
  });

  test('one upload at a time', () async {
    final pending = Completer<ProcessedImage>();
    final processor = FakeProcessor(pending);
    final service = ImageUploadService(
      processor: processor,
      api: FakeUploadApi(),
    );
    final first = service.upload(source);
    expect(service.busy, isTrue);
    expect(await codeOf(service.upload(source)), 'upload_in_progress');
    pending.complete(processed());
    await first;
    expect(processor.calls, 1);
    expect(service.busy, isFalse);
  });

  test('every upload code has a translated message (TR and EN)', () {
    const generic = {
      'bad_request',
      'origin_not_allowed',
      'method_not_allowed',
      'length_required',
      'server_error',
      'parse_error',
      'unknown',
    };
    for (final locale in const [Locale('tr'), Locale('en')]) {
      final l = lookupAppLocalizations(locale);
      for (final code in {
        ...ImageUploadError.serverCodes,
        ...ImageUploadError.clientCodes,
      }) {
        final text = l.adminUploadErrorMessage(code);
        expect(text, isNotEmpty);
        expect(text.contains(code), isFalse, reason: code);
        if (generic.contains(code)) {
          expect(text, l.adminUploadErrorGeneric, reason: code);
        } else {
          expect(text, isNot(l.adminUploadErrorGeneric), reason: code);
        }
      }
      for (final f in ImageProcessFailure.values) {
        expect(ImageUploadError.clientCodes, contains(f.code));
      }
    }
  });
}
