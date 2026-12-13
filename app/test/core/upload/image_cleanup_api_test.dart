import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/upload/image_cleanup_api.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

void main() {
  test('calls admin-file-cleanup without any body or key', () async {
    final names = <String>[];
    final api = SupabaseImageCleanupApi((name) async {
      names.add(name);
      return sb.FunctionResponse(
        data: {'deleted': 3, 'failed': 1},
        status: 200,
      );
    });
    final r = await api.run();
    expect(names, ['admin-file-cleanup']);
    expect(r!.deleted, 3);
    expect(r.failed, 1);
  });

  test('never throws: every failure is null', () async {
    for (final thrown in <Object>[
      const sb.FunctionsFetchException(details: 'cors'),
      sb.FunctionsHttpException(
        status: 403,
        details: {'error': 'admin_required'},
      ),
      StateError('boom'),
    ]) {
      final api = SupabaseImageCleanupApi((name) => throw thrown);
      expect(await api.run(), isNull);
    }
  });

  test('an unexpected body is null as well', () async {
    for (final data in <Object?>[
      null,
      'x',
      {'deleted': 'a', 'failed': 0},
      {},
    ]) {
      final api = SupabaseImageCleanupApi(
        (name) async => sb.FunctionResponse(data: data, status: 200),
      );
      expect(await api.run(), isNull, reason: '$data');
    }
  });
}
