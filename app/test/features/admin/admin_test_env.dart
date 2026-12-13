import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/app/app_router.dart';
import 'package:histoguessr/core/api/models/admin_models.dart';
import 'package:histoguessr/core/providers.dart';
import 'package:histoguessr/core/storage/image_url_builder.dart';
import 'package:histoguessr/core/upload/image_cleanup_api.dart';
import 'package:histoguessr/features/guess/guess_providers.dart';

import '../../helpers/fake_auth_gateway.dart';
import '../guess/guess_test_app.dart';
import '../login/login_test_env.dart';

/// A8.5: counts how often the file cleanup was asked for.
class FakeImageCleanupApi implements ImageCleanupApi {
  int runs = 0;

  @override
  Future<ImageCleanupResult?> run() async {
    runs++;
    return const ImageCleanupResult(deleted: 0, failed: 0);
  }
}

/// A signed-in permanent account with a scripted admin status; the real
/// router, fake gateway and fake API (same shape as [LoginEnv]).
class AdminEnv extends LoginEnv {
  AdminEnv({
    FakeAuthGateway? gateway,
    super.initialLocation = AppRoutes.admin,
    AdminStatus status = adminOk,
  }) : super(
         gateway:
             gateway ??
             FakeAuthGateway(
               userId: 'admin-user-0001',
               anonymous: false,
               email: 'admin@example.com',
             ),
       ) {
    api.adminStatus = status;
  }

  /// A8.5: the cleanup Edge Function (never called for real).
  final FakeImageCleanupApi cleanup = FakeImageCleanupApi();

  @override
  List<Override> get overrides => [
    ...super.overrides,
    imageCleanupApiProvider.overrideWithValue(cleanup),
    imageUrlBuilderProvider.overrideWithValue(
      ImageUrlBuilder('https://img.example.test'),
    ),
    guessImageProviderProvider.overrideWithValue(
      (_) => MemoryImage(fakePhotoBytes),
    ),
  ];

  /// Admin with a verified factor and an MFA-verified session.
  static const AdminStatus adminOk = AdminStatus(
    isAdmin: true,
    mfaEnrolled: true,
    aal: 'aal2',
  );

  /// Admin with a verified factor, session not yet verified.
  static const AdminStatus adminAal1 = AdminStatus(
    isAdmin: true,
    mfaEnrolled: true,
    aal: 'aal1',
  );

  /// Admin who has not enrolled a factor yet.
  static const AdminStatus adminNoFactor = AdminStatus(
    isAdmin: true,
    mfaEnrolled: false,
    aal: 'aal1',
  );

  /// Extra settling for the multi-step admin flows.
  Future<void> settleMore(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }
}

/// Provider container of the running app (for provider assertions).
ProviderContainer containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp).first));
