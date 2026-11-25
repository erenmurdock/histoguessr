import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:histoguessr/core/providers.dart';
import 'package:histoguessr/core/upload/file_pick.dart';
import 'package:histoguessr/core/upload/image_upload_api.dart';
import 'package:histoguessr/core/upload/image_upload_service.dart';
import 'package:histoguessr/core/upload/upload_error.dart';
import 'package:histoguessr/features/admin/bulk_import/bulk_controller.dart';
import 'package:histoguessr/features/game_over/game_over_providers.dart';

import '../../../core/upload/image_dimensions_test.dart' show jpeg;
import '../../../helpers/fake_game_api.dart';
import '../../game_over/game_over_test_env.dart';
import '../admin_test_env.dart';

import 'package:histoguessr/app/app_router.dart';

/// A chosen image file: the bytes are a tiny JPEG header of [w] x [h]; the
/// reported [size] is what the size rules see. Counts full reads.
class FakeFile {
  FakeFile(
    this.name, {
    int w = 1600,
    int h = 1066,
    this.size = 2 * 1024 * 1024,
    this.orientation,
  }) : _bytes = jpeg(w, h, orientation: orientation);

  final String name;
  final int size;
  final int? orientation;
  final Uint8List _bytes;
  int fullReads = 0;
  int prefixReads = 0;

  PickedFileHandle get handle => PickedFileHandle(
    name: name,
    size: size,
    read: (max) async {
      if (max == null) {
        fullReads++;
        return _bytes;
      }
      prefixReads++;
      return Uint8List.sublistView(_bytes, 0, math.min(max, _bytes.length));
    },
  );
}

/// The upload pipeline: a script of results per call (an [UploadedImage] or
/// an [ImageUploadError]; the default is a success with a fresh id), the
/// number of calls and the most uploads ever in flight together.
class FakeBulkUpload implements ImageUploadService {
  final List<Object> script = [];
  int calls = 0;
  int inFlight = 0;
  int maxInFlight = 0;

  /// Runs after the call with this number started (1-based), before it ends.
  void Function(int call)? onCall;

  /// When set, every upload waits for it before it ends.
  Completer<void>? gate;

  @override
  Future<UploadedImage> upload(Uint8List source) async {
    calls++;
    inFlight++;
    maxInFlight = math.max(maxInFlight, inFlight);
    try {
      onCall?.call(calls);
      await Future<void>.delayed(Duration.zero);
      final g = gate;
      if (g != null) await g.future;
      final index = calls - 1;
      final r = index < script.length ? script[index] : null;
      if (r is ImageUploadError) throw r;
      if (r is UploadedImage) return r;
      return UploadedImage(
        uploadId:
            '00000000-0000-4000-8000-${calls.toString().padLeft(12, '0')}',
        storageKey: '0123456789abcdef0123456789abcdef.webp',
        width: 1600,
        height: 1066,
        bytesFull: 1000,
        bytesThumb: 100,
      );
    } finally {
      inFlight--;
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

/// Everything the bulk import needs, faked.
class BulkHarness {
  BulkHarness() {
    // An empty pool unless a test fills it.
    api.adminPageBuilder = (limit, offset) =>
        makeAdminPage(total: 0, limit: limit, offset: offset);
  }

  final FakeGameApi api = FakeGameApi();
  final FakeBulkUpload upload = FakeBulkUpload();
  final FakeShareActions share = FakeShareActions();

  List<PickedFileHandle> csvChoice = [];
  List<PickedFileHandle> imageChoice = [];

  List<Override> get overrides => [
    gameApiProvider.overrideWithValue(api),
    imageUploadServiceProvider.overrideWithValue(upload),
    shareActionsProvider.overrideWithValue(share),
    csvFilePickerProvider.overrideWithValue(() async => csvChoice),
    imageFilesPickerProvider.overrideWithValue(() async => imageChoice),
  ];

  ProviderContainer container() {
    final c = ProviderContainer(overrides: overrides);
    c.listen(bulkImportControllerProvider, (_, _) {});
    return c;
  }

  void setCsv(String text, {String name = 'import.csv'}) {
    final bytes = Uint8List.fromList(utf8.encode(text));
    csvChoice = [
      PickedFileHandle(
        name: name,
        size: bytes.length,
        read: (max) async => max == null ? bytes : bytes.sublist(0, max),
      ),
    ];
  }

  void setImages(List<FakeFile> files) {
    imageChoice = [for (final f in files) f.handle];
  }
}

/// A chosen file that holds [bytes].
PickedFileHandle bytesHandle(String name, List<int> bytes) {
  final data = Uint8List.fromList(bytes);
  return PickedFileHandle(
    name: name,
    size: data.length,
    read: (max) async => max == null ? data : data.sublist(0, max),
  );
}

/// UTF-8 text of [bytes] without a leading byte order mark.
String utf8Decode(List<int> bytes) {
  final b =
      bytes.length >= 3 &&
          bytes[0] == 0xEF &&
          bytes[1] == 0xBB &&
          bytes[2] == 0xBF
      ? bytes.sublist(3)
      : bytes;
  return utf8.decode(b);
}

/// An admin on `/admin/gorsel/toplu`: the real router and screen, fake API,
/// fake upload and fake choosers.
class BulkEnv extends AdminEnv {
  BulkEnv() : super(initialLocation: AppRoutes.adminBulk) {
    api.adminPageBuilder = (limit, offset) =>
        makeAdminPage(total: 0, limit: limit, offset: offset);
  }

  final FakeBulkUpload upload = FakeBulkUpload();
  List<PickedFileHandle> csvChoice = [];
  List<PickedFileHandle> imageChoice = [];

  @override
  List<Override> get overrides => [
    ...super.overrides,
    imageUploadServiceProvider.overrideWithValue(upload),
    csvFilePickerProvider.overrideWithValue(() async => csvChoice),
    imageFilesPickerProvider.overrideWithValue(() async => imageChoice),
  ];

  void setCsv(String text) =>
      csvChoice = [bytesHandle('import.csv', utf8.encode(text))];

  void setImages(List<FakeFile> files) =>
      imageChoice = [for (final f in files) f.handle];
}
