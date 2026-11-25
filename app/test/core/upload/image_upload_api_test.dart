import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/upload/image_upload_api.dart';
import 'package:histoguessr/core/upload/upload_error.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

class _Call {
  _Call(this.name, this.files);

  final String name;
  final List<sb.MultipartFile> files;
}

void main() {
  final full = Uint8List.fromList([1, 2, 3, 4]);
  final thumb = Uint8List.fromList([5, 6]);
  const okBody = {
    'upload_id': '11111111-2222-4333-8444-555555555555',
    'storage_key': '0123456789abcdef0123456789abcdef.webp',
    'width': 1600,
    'height': 1067,
  };

  Future<String> codeFor(Object thrown) async {
    final api = SupabaseImageUploadApi((name, files) => throw thrown);
    try {
      await api.upload(full: full, thumb: thumb);
    } on ImageUploadError catch (e) {
      return e.code;
    }
    fail('expected an ImageUploadError');
  }

  test('calls admin-upload with exactly the two files', () async {
    final calls = <_Call>[];
    final api = SupabaseImageUploadApi((name, files) async {
      calls.add(_Call(name, files));
      return sb.FunctionResponse(data: okBody, status: 200);
    });
    final result = await api.upload(full: full, thumb: thumb);
    expect(result.uploadId, okBody['upload_id']);
    expect(result.storageKey, okBody['storage_key']);
    expect((result.width, result.height), (1600, 1067));

    final call = calls.single;
    expect(call.name, 'admin-upload');
    expect(call.files.map((f) => f.field), ['full', 'thumb']);
    expect(call.files.map((f) => f.filename), ['full.webp', 'thumb.webp']);
    expect(await call.files[0].finalize().toBytes(), full);
    expect(await call.files[1].finalize().toBytes(), thumb);
  });

  test('server codes are passed on', () async {
    for (final code in ImageUploadError.serverCodes) {
      expect(
        await codeFor(
          sb.FunctionsHttpException(status: 422, details: {'error': code}),
        ),
        code,
      );
    }
  });

  test('unknown bodies never leak', () async {
    expect(
      await codeFor(
        const sb.FunctionsHttpException(
          status: 500,
          details: {'error': 'some internal text'},
        ),
      ),
      'server_error',
    );
    expect(
      await codeFor(
        const sb.FunctionsHttpException(status: 500, details: 'stack trace'),
      ),
      'server_error',
    );
    expect(
      await codeFor(
        const sb.FunctionsRelayException(status: 502, details: 'relay'),
      ),
      'server_error',
    );
  });

  test('gateway 401 (Invalid JWT) and 404 get their own codes', () async {
    expect(
      await codeFor(
        const sb.FunctionsHttpException(
          status: 401,
          details: {'code': 401, 'message': 'Invalid JWT'},
        ),
      ),
      'gateway_unauthorized',
    );
    expect(
      await codeFor(
        const sb.FunctionsHttpException(status: 404, details: 'Not Found'),
      ),
      'function_missing',
    );
  });

  test('transport failures are network_error', () async {
    expect(
      await codeFor(const sb.FunctionsFetchException(details: 'offline')),
      'network_error',
    );
  });

  test('a success body that breaks the contract is parse_error', () async {
    final api = SupabaseImageUploadApi(
      (name, files) async =>
          sb.FunctionResponse(data: {'upload_id': 1}, status: 200),
    );
    try {
      await api.upload(full: full, thumb: thumb);
      fail('expected an error');
    } on ImageUploadError catch (e) {
      expect(e.code, 'parse_error');
    }
  });

  test('the error text carries only the code', () {
    expect(
      const ImageUploadError('mfa_required').toString(),
      'ImageUploadError(mfa_required)',
    );
  });
}
