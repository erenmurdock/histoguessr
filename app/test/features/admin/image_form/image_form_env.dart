import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/app/app_router.dart';
import 'package:histoguessr/core/providers.dart';
import 'package:histoguessr/core/upload/file_pick.dart';
import 'package:histoguessr/core/upload/image_upload_api.dart';
import 'package:histoguessr/core/upload/image_upload_service.dart';
import 'package:histoguessr/core/upload/upload_error.dart';

import 'package:histoguessr/features/guess/guess_providers.dart';

import '../../../helpers/fake_auth_gateway.dart';
import '../../../helpers/fake_guess_map.dart';
import '../admin_test_env.dart';

/// The upload pipeline as the form sees it: scripted result, call count.
class FakeUploadService implements ImageUploadService {
  /// An [UploadedImage] or an [ImageUploadError] to throw.
  Object result = const UploadedImage(
    uploadId: '11111111-2222-4333-8444-555555555555',
    storageKey: '0123456789abcdef0123456789abcdef.webp',
    width: 1600,
    height: 1067,
    bytesFull: 412 * 1024,
    bytesThumb: 38 * 1024,
  );
  int calls = 0;

  @override
  Future<UploadedImage> upload(Uint8List source) async {
    calls++;
    final r = result;
    if (r is UploadedImage) return r;
    throw r as ImageUploadError;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

/// An admin on the image form routes (fake gateway, fake API, fake upload).
class FormEnv extends AdminEnv {
  FormEnv({
    super.initialLocation = AppRoutes.adminImageNew,
    super.gateway,
    super.status,
    this.pickedFile = true,
  });

  final FakeUploadService upload = FakeUploadService();

  /// The stand-in for the platform-view map (and what it was asked to draw).
  final FakeMapProbe probe = FakeMapProbe();

  /// false = the chooser is cancelled.
  final bool pickedFile;
  int pickCalls = 0;

  @override
  List<Override> get overrides => [
    ...super.overrides,
    guessMapBuilderProvider.overrideWithValue(probe.build),
    imageUploadServiceProvider.overrideWithValue(upload),
    imageFilePickerProvider.overrideWithValue(() async {
      pickCalls++;
      return pickedFile
          ? PickedFile('photo.jpg', Uint8List.fromList([1, 2, 3]))
          : null;
    }),
  ];

  /// A signed-in permanent admin account.
  static FakeAuthGateway adminGateway() => FakeAuthGateway(
    userId: 'admin-user-0001',
    anonymous: false,
    email: 'admin@example.com',
  );
}

ProviderContainer formContainer(WidgetTester tester) => containerOf(tester);
